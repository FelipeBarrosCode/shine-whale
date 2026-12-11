#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 || $# -gt 3 ]]; then
    printf 'Usage: %s SERVER_IP:UDP_PORT [CLIENT_IDENTITY_DIR] [NATIVE_RELAY_BINARY]\n' "$0" >&2
    exit 2
fi

root=$(cd -- "$(dirname -- "$0")/.." && pwd)
identity=${2:-"$root/.relay/client"}
if [[ $# -eq 3 ]]; then
    relay=$3
elif [[ $(uname -s)-$(uname -m) == Linux-x86_64 ]]; then
    relay=$root/artifacts/linux-x86_64/noland-docker-relay-diagnostics
else
    printf 'Build the native client relay as described in README.md, then pass its path as argument 3.\n' >&2
    exit 1
fi

exec "$relay" --certificate "$identity/certificate" --private-key "$identity/private-key" \
    --peer-issuer "$identity/peer-issuer" --peer-leaf "$identity/peer-leaf" \
    --lifetime-seconds 28800 desktop --remote "$1" --moonlight-loopback 127.0.0.1
