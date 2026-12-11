#!/usr/bin/env bash
set -euo pipefail

root=/opt/shine-whale
identity=/run/shine-whale/relay
runtime=/opt/noland/runtime
supervisor=(supervisorctl -c "$runtime/supervisord.conf")
child=

fail() { printf 'Shine Whale: %s\n' "$*" >&2; exit 1; }

cleanup() {
    if [[ -n $child ]]; then
        kill -TERM "$child" 2>/dev/null || true
        wait "$child" 2>/dev/null || true
    fi
    if [[ -S $runtime/control/supervisor.sock ]]; then
        timeout 3 "${supervisor[@]}" shutdown >/dev/null 2>&1 || true
        for ((attempt = 0; attempt < 12; attempt++)); do
            [[ -S $runtime/control/supervisor.sock ]] || break
            sleep 1
        done
    fi
}

run_child() {
    "$@" <&0 &
    child=$!
    wait "$child"
    child=
}

[[ $EUID == 0 ]] || fail 'Run as container root; Sunshine drops to the managed desktop user.'
for name in certificate private-key peer-issuer peer-leaf; do
    file=$identity/$name
    [[ -f $file && ! -L $file && -s $file ]] || fail "Missing $name; mount the server identity directory at $identity."
done
[[ $(stat -c '%a' "$identity/private-key") == 600 ]] || fail 'The relay private key must have mode 0600.'

mapfile -t versions < <(nvidia-smi --query-gpu=driver_version --format=csv,noheader,nounits)
[[ ${#versions[@]} -gt 0 && ${versions[0]} =~ ^[0-9]+(\.[0-9]+){1,3}$ ]] ||
    fail 'No usable NVIDIA GPU detected. Check the host driver, Container Toolkit, and GPU selection.'
driver=${versions[0]}
driver_dir=/opt/nvidia-drivers/lib64
mkdir -p "$driver_dir"

# No Land's startup expects the Vast-style directory. Standard Toolkit mounts
# can instead provide the same two Xorg modules in Ubuntu's driver directories.
for module in nvidia_drv.so "libglxserver_nvidia.so.$driver"; do
    [[ -f $driver_dir/$module ]] && continue
    for directory in /usr/lib/xorg/modules/drivers /usr/lib/xorg/modules/extensions \
        /usr/lib/x86_64-linux-gnu /usr/lib/x86_64-linux-gnu/nvidia/xorg \
        /usr/lib64 /usr/local/nvidia/lib64; do
        if [[ -f "$directory/$module" ]]; then
            ln -sfn "$directory/$module" "$driver_dir/$module"
            break
        fi
    done
    [[ -f $driver_dir/$module ]] ||
        fail "The host driver did not supply $module. Mount the matching NVIDIA Xorg modules read-only at $driver_dir."
done

trap cleanup EXIT
trap 'exit 143' TERM
trap 'exit 130' INT

export NOLAND_INSTANCE_ID=${NOLAND_INSTANCE_ID:-${CONTAINER_ID:-1}}
run_child python3 -I -B "$root/bootstrap/install-proot-next.py" "$NOLAND_INSTANCE_ID" packaged \
    < "$root/artifacts/proot-x86_64"

config=$(base64 -w0 "$root/config/sunshine.conf")
if [[ -n ${SHINE_WHALE_EDID_FILE:-} ]]; then
    edid=$(base64 -w0 "$SHINE_WHALE_EDID_FILE")
else
    edid=$(<"$root/config/edid-1080p60.base64")
fi
run_child python3 -I -B "$root/bootstrap/startup-sunshine-x11.py" shine_whale \
    "$config" start "$edid" "${SHINE_WHALE_GPU_BUS_ID:-}"

printf 'Shine Whale: Sunshine ready on container loopback; waiting for a pinned QUIC client on UDP 6240.\n'
run_child /opt/noland/docker-relay/noland-docker-relay \
    --certificate "$identity/certificate" --private-key "$identity/private-key" \
    --peer-issuer "$identity/peer-issuer" --peer-leaf "$identity/peer-leaf" \
    --lifetime-seconds "${SHINE_WHALE_RELAY_SECONDS:-28800}" \
    container --listen 0.0.0.0:6240
