#!/usr/bin/env bash
# Smoke test for a deployed mosdns configuration.
# Runs mosdns with the deployed config/rules and exercises every routing feature
# that can be validated deterministically, plus a fixture pass for empty rule lists.
set -euo pipefail

MOSDNS_BIN=${MOSDNS_BIN:?MOSDNS_BIN is required}
MOSDNS_CONFIG=${MOSDNS_CONFIG:-/etc/mosdns/config.yaml}
MOSDNS_DIR=${MOSDNS_DIR:-$(dirname "$MOSDNS_CONFIG")}
MOSDNS_PORT=${MOSDNS_PORT:-5353}
MOSDNS_LOG=${MOSDNS_LOG:-/tmp/mosdns-smoke.log}
FIXTURE_FILES="blocklist.txt whitelist.txt redirect.txt ddnslist.txt"

MOSDNS_PID=""
RULE_DIR=""
FIXTURE_BACKUP=""

pass() { echo "PASS: $*"; }
fail() { echo "FAIL: $*" >&2; exit 1; }

stop_mosdns() {
  if [ -n "$MOSDNS_PID" ] && kill -0 "$MOSDNS_PID" 2>/dev/null; then
    kill -TERM "$MOSDNS_PID" 2>/dev/null || true
    wait "$MOSDNS_PID" 2>/dev/null || true
  fi
  MOSDNS_PID=""
}

cleanup() {
  local rc=$?
  stop_mosdns
  if [ -n "$FIXTURE_BACKUP" ] && [ -d "$FIXTURE_BACKUP" ]; then
    for f in $FIXTURE_FILES; do
      if [ -f "$FIXTURE_BACKUP/$f" ] && [ -n "$RULE_DIR" ]; then
        cp "$FIXTURE_BACKUP/$f" "$RULE_DIR/$f"
      fi
    done
    rm -rf "$FIXTURE_BACKUP"
  fi
  if [ -n "$RULE_DIR" ] && [ -f "$RULE_DIR/hosts.txt.smoke-bak" ]; then
    mv "$RULE_DIR/hosts.txt.smoke-bak" "$RULE_DIR/hosts.txt"
  fi
  if [ "$rc" -ne 0 ] && [ -f "$MOSDNS_LOG" ]; then
    echo "--- mosdns.log (tail) ---" >&2
    tail -n 80 "$MOSDNS_LOG" >&2 || true
  fi
  exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

start_mosdns() {
  : > "$MOSDNS_LOG"
  "$MOSDNS_BIN" start -d "$MOSDNS_DIR" -c "$MOSDNS_CONFIG" > "$MOSDNS_LOG" 2>&1 &
  MOSDNS_PID=$!
  for _ in $(seq 1 45); do
    if grep -q "all plugins are loaded" "$MOSDNS_LOG"; then
      sleep 0.3
      if ! kill -0 "$MOSDNS_PID" 2>/dev/null; then
        fail "mosdns exited right after plugin load"
      fi
      return 0
    fi
    if ! kill -0 "$MOSDNS_PID" 2>/dev/null; then
      fail "mosdns exited before plugins loaded"
    fi
    sleep 1
  done
  fail "mosdns startup timed out after 45s"
}

dig_cmd() {
  dig @127.0.0.1 -p "$MOSDNS_PORT" "$@" +time=8 +tries=2
}

a_records() {
  dig_cmd "$1" A +short | grep -E '^[0-9]{1,3}(\.[0-9]{1,3}){3}$' || true
}

a_field() {
  awk -v f="$1" '$4 == "A" && $5 ~ /^[0-9]+\./ {print $f; exit}'
}

assert_a() {
  local name="$1" out=""
  for _ in 1 2 3; do
    out=$(a_records "$name")
    [ -n "$out" ] && break
    sleep 2
  done
  [ -n "$out" ] || fail "expected A record for $name"
  pass "A $name -> $(echo "$out" | tr '\n' ' ')"
}

assert_status() {
  local name="$1" qtype="$2" expected="$3" out
  out=$(dig_cmd "$name" "$qtype" | awk -F'status: ' '/status:/ {split($2, a, ","); print a[1]; exit}')
  [ "$out" = "$expected" ] || fail "expected $name $qtype status=$expected, got '${out:-<none>}'"
  pass "$name $qtype status=$out"
}

config_file_paths() {
  grep -E '^[[:space:]]*(-[[:space:]]+/|dump_file:[[:space:]]+/)' "$MOSDNS_CONFIG" |
    sed -E 's/^[[:space:]]*(-[[:space:]]+|dump_file:[[:space:]]+)//' |
    sed -E 's/^["'\'']|["'\'']$//g' |
    sort -u
}

audit_dependencies() {
  local p count=0
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    count=$((count + 1))
    case "$p" in
      *.dump)
        if [ ! -d "$(dirname "$p")" ] || [ ! -w "$(dirname "$p")" ]; then
          echo "missing or unwritable directory for $p" >&2
          return 1
        fi
        ;;
      *)
        if [ ! -f "$p" ]; then
          echo "missing dependency file: $p" >&2
          return 1
        fi
        ;;
    esac
  done < <(config_file_paths)
  if [ "$count" -eq 0 ]; then
    echo "no file dependencies found in $MOSDNS_CONFIG" >&2
    return 1
  fi
  echo "$count"
}

echo "== Deployment dependency audit =="
dep_count=$(audit_dependencies)
pass "dependencies exist ($dep_count paths referenced by $MOSDNS_CONFIG)"
rule_file=$(config_file_paths | grep -E '\.txt$' | head -n 1 || true)
[ -n "$rule_file" ] || fail "no rule file paths found in $MOSDNS_CONFIG"
RULE_DIR=$(dirname "$rule_file")
[ -d "$RULE_DIR" ] || fail "rule directory not found: $RULE_DIR"

echo "== Phase 1: deployed config functional tests =="
start_mosdns
pass "mosdns started, all plugins loaded"

hosts_result=$(a_records dns.google)
if ! echo "$hosts_result" | grep -qE '^8\.8\.(4\.4|8\.8)$'; then
  fail "hosts: expected 8.8.4.4/8.8.8.8 for dns.google, got '${hosts_result:-<empty>}'"
fi
pass "hosts: dns.google -> $(echo "$hosts_result" | tr '\n' ' ')"

assert_a baidu.com       # geosite_cn -> forward_local (AliDNS DoH)
assert_a google.com      # geosite_no_cn -> forward_remote (Cloudflare DoH)
assert_a bing.com        # whitelist -> forward_local
assert_a apple.com       # geosite_apple -> apple_domain_fallback
assert_a openai.com      # prefer_ipv4 domain

aaaa_result=$(dig_cmd openai.com AAAA +short | grep -E ':' || true)
[ -z "$aaaa_result" ] || fail "prefer_ipv4: expected openai.com AAAA to be filtered, got '$aaaa_result'"
pass "prefer_ipv4: openai.com AAAA filtered"

fallback_out=$(dig_cmd example.org A)
fallback_ip=$(echo "$fallback_out" | a_field 5)
[ -n "$fallback_ip" ] || fail "fallback: example.org did not resolve"
pass "fallback: example.org -> $fallback_ip"

ttl_out=$(dig_cmd taobao.com A)
ttl_ip=$(echo "$ttl_out" | a_field 5)
ttl=$(echo "$ttl_out" | a_field 2)
[ -n "$ttl_ip" ] || fail "TTL override: taobao.com did not resolve"
if [ -z "$ttl" ] || [ "$ttl" -lt 590 ] || [ "$ttl" -gt 86400 ]; then
  fail "TTL override: taobao.com ttl='$ttl' not in 590..86400"
fi
pass "TTL override: taobao.com -> $ttl_ip ttl=$ttl"

ad_domain=$(grep -v '^#' "$RULE_DIR/geosite_category-ads-all.txt" | grep -m1 -E '^[A-Za-z0-9.-]+$' || true)
[ -n "$ad_domain" ] || fail "no usable domain found in geosite_category-ads-all.txt"
assert_status "$ad_domain" A NXDOMAIN
assert_status example.com TYPE65 NXDOMAIN
assert_status 1.0.0.10.in-addr.arpa PTR NXDOMAIN

stop_mosdns
cache_entries=$(grep 'cache dumped' "$MOSDNS_LOG" | tail -n 1 | grep -oE '"entries": [0-9]+' | grep -oE '[0-9]+' || true)
if [ -z "$cache_entries" ] || [ "$cache_entries" -le 0 ]; then
  fail "lazy_cache: expected cache entries after queries, got '${cache_entries:-none}'"
fi
pass "lazy_cache: dumped $cache_entries entries on shutdown"

echo "== Phase 2: fixture pass for empty rule lists =="
FIXTURE_BACKUP=$(mktemp -d)
for f in $FIXTURE_FILES; do
  cp "$RULE_DIR/$f" "$FIXTURE_BACKUP/$f"
done
printf 'domain:example.org\n' >> "$RULE_DIR/blocklist.txt"
printf 'domain:example.com\n' >> "$RULE_DIR/whitelist.txt"
printf 'domain:example.com\n' >> "$RULE_DIR/blocklist.txt"
printf 'redirect.smoke.test dns.google\n' >> "$RULE_DIR/redirect.txt"
printf 'domain:example.net\n' >> "$RULE_DIR/ddnslist.txt"

start_mosdns
pass "mosdns restarted with fixtures, all plugins loaded"

assert_status example.org A NXDOMAIN
assert_a example.com     # whitelist takes precedence over blocklist
assert_a redirect.smoke.test
ddns_out=$(dig_cmd example.net A)
ddns_ip=$(echo "$ddns_out" | a_field 5)
ddns_ttl=$(echo "$ddns_out" | a_field 2)
[ -n "$ddns_ip" ] || fail "ddnslist: example.net did not resolve"
[ "$ddns_ttl" = "5" ] || fail "ddnslist: expected ttl=5 for example.net, got '$ddns_ttl'"
pass "ddnslist: example.net -> $ddns_ip ttl=$ddns_ttl"

stop_mosdns
for f in $FIXTURE_FILES; do
  cp "$FIXTURE_BACKUP/$f" "$RULE_DIR/$f"
done
rm -rf "$FIXTURE_BACKUP"
FIXTURE_BACKUP=""

echo "== Phase 3: missing dependency detection self-check =="
mv "$RULE_DIR/hosts.txt" "$RULE_DIR/hosts.txt.smoke-bak"
if audit_dependencies >/dev/null 2>&1; then
  mv "$RULE_DIR/hosts.txt.smoke-bak" "$RULE_DIR/hosts.txt"
  fail "dependency audit did not fail when hosts.txt was missing"
fi
mv "$RULE_DIR/hosts.txt.smoke-bak" "$RULE_DIR/hosts.txt"
pass "dependency audit rejects a missing rule file"

echo "ALL SMOKE TESTS PASSED"
