#!/bin/sh
#
# Filename: mosdns-rule-update_for_docker.sh
# Author: Cao Lei <caolei@mail.com>
# Date: 2024/06/03 -2024/06/04
# Version: 1.0.1
# Description: This script is used to initialize and update mosdns rule data (Limited to docker mirroring: caleee/mosdns:latest)
# Usage: Run this script as root: chmod +x mosdns-rule-update_for_docker.sh && ./mosdns-rule-update_for_docker.sh
# Note: Ensure that you understand every command's behaviour and be careful when identifying large files
#
# For crontab: cp mosdns-rule-update_for_docker.sh /etc/periodic/daily/
#

API_URL="https://api.github.com/repos/caleee/mosdns/releases/latest"
RES_URL="https://github.com/caleee/mosdns/releases/download"
URL=$(curl -s $API_URL | grep -o "$RES_URL/v.*.tar.gz" | tail -1)
SHA_URL=$(curl -s $API_URL | grep -o "$RES_URL/v.*.tar.gz.sha256sum" | tail -1)
FILE=$(basename "$URL")
SHA_FILE=$(basename "$SHA_URL")
LOG_FILE="/var/log/mosdns-rule-update.log"
FINGERPRINT_FILE="/etc/mosdns/rule-release.sha256"
SKIPPED=0
TMP_DIR=$(mktemp -d) && cd "$TMP_DIR" || exit 1
trap 'cd - > /dev/null && rm -rf "$TMP_DIR"' EXIT

log() {
    status="$1"
    cmd="$2"
    message="$3"
    datetime=$(date '+%Y-%m-%dT%H:%M:%S.%6N%:z')
    script_name=$(basename "$0")
    user=$(whoami)
    echo "${datetime} ${status} ${script_name} (${user}) CMD (${cmd}) MSG (${message})" >>"${LOG_FILE}"
}

check_url() {
    log "INFO" "check_url" "Check whether the URL exists."

    if [ -z "$URL" ]; then
        log "ERROR" "curl" "The file download address was not found."
        exit 1
    fi

    if [ -z "$SHA_URL" ]; then
        log "ERROR" "curl" "The SHA256SUM file download address was not found."
        exit 1
    fi
}

download_checksum() {
    log "INFO" "download_checksum" "Downloading ${SHA_FILE}..."
    if ! curl --connect-timeout 5 -m 10 --ipv4 -kfsSLO "$SHA_URL"; then
        log "ERROR" "curl" "Download ${SHA_FILE} failed."
        exit 1
    fi
    log "INFO" "download_checksum" "Download ${SHA_FILE} successfully."
}

download_and_verify() {
    log "INFO" "download_and_verify" "Downloading ${FILE}..."
    if ! curl --connect-timeout 5 -m 60 --ipv4 -kfsSLO "$URL"; then
        log "ERROR" "curl" "Download ${FILE} failed."
        exit 1
    fi
    log "INFO" "download_and_verify" "Download ${FILE} successfully."

    log "INFO" "download_and_verify" "Verify ${SHA_FILE} checksum..."
    if ! sha256sum -c -s "${SHA_FILE}"; then
        log "ERROR" "sha256 --check ${SHA_FILE}" "Verify ${SHA_FILE} failed."
        exit 1
    fi
    log "INFO" "download_and_verify" "Verify ${SHA_FILE} successfully."
}

unpick() {
    log "INFO" "unpick" "Unpacking ${FILE}..."
    if ! tar xzf "$FILE" -C /; then
        log "ERROR" "tar" "Unpacking ${FILE} failed."
        exit 1
    fi
    log "INFO" "unpick" "Mosdns data unpick successfully."
}

restart() {
    log "INFO" "restart" "Signalling PID 1 (mosdns) with SIGTERM; the container restart policy will restart it."
    # mosdns runs as PID 1 (see Dockerfile CMD with exec) and handles SIGTERM.
    # BusyBox reboot (without -f) only sends SIGTERM to PID 1, which a shell PID 1
    # ignores; reboot -f is blocked by the default Docker seccomp profile (no CAP_SYS_BOOT).
    # Keep the container restart policy enabled (e.g. --restart always).
    kill -TERM 1
}

update() {
    check_url
    download_checksum
    if [ -f "$FINGERPRINT_FILE" ] && cmp -s "$SHA_FILE" "$FINGERPRINT_FILE"; then
        log "INFO" "update" "Rule data unchanged; skipping update."
        SKIPPED=1
        return 0
    fi
    SKIPPED=0
    download_and_verify
    unpick
    if ! cp "$SHA_FILE" "$FINGERPRINT_FILE"; then
        log "ERROR" "cp" "Failed to update ${FINGERPRINT_FILE}."
        exit 1
    fi
}

if [ $# -eq 0 ]; then
    update
    if [ "$SKIPPED" -eq 1 ]; then
        log "INFO" "main" "Rule data unchanged; container restart skipped."
    else
        restart
    fi
else
    case "$1" in
    update)
        update
        ;;
    *)
        echo "Usage: $0 update"
        exit 1
        ;;
    esac
fi
