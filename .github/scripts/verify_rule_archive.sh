#!/usr/bin/env bash
# Verify the rule release archive contract: layout and optional checksum format.
set -euo pipefail

ARCHIVE=${1:?usage: verify_rule_archive.sh <mosdns-rule.tar.gz> [<mosdns-rule.tar.gz.sha256sum>]}
SHA_FILE=${2:-}

entries=$(tar -tzf "$ARCHIVE")
bad=$(printf '%s\n' "$entries" | grep -vE '^etc/($|mosdns/($|rule/($|[^/]+\.txt$)))' || true)
if [ -n "$bad" ]; then
  echo "Unexpected archive entries in $ARCHIVE:" >&2
  echo "$bad" >&2
  exit 1
fi

if [ -n "$SHA_FILE" ]; then
  line_count=$(wc -l < "$SHA_FILE")
  if [ "$line_count" -ne 1 ] || ! grep -qxE '^[0-9a-f]{64}  mosdns-rule\.tar\.gz$' "$SHA_FILE"; then
    echo "Invalid checksum file format: $SHA_FILE" >&2
    exit 1
  fi
fi
