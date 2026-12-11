# Shine Whale

No Land's Docker Sunshine host, on Ubuntu 24.04 (`linux/amd64`). It starts the
same patched **Sunshine 2026.516.143833+noland.2** used by No Land's Docker
provisioning, in a dedicated KDE Plasma X11 desktop with NVIDIA NvFBC/NVENC
and private PipeWire audio. Keyboard and mouse use XTEST. The Sunshine package
also carries the Selkies gamepad helper for compatible PRoot applications.

**Only one port is published: `6240/udp`.** The No Land QUIC relay uses mutual
TLS and exact peer-certificate pins to carry GameStream and RTSP between the
client and container loopback. The public endpoint speaks QUIC, not native
Moonlight. Sunshine's management API on `47990/tcp` stays inside the container
and is outside the relay's allowlist.

## Requirements

- A Linux x86-64 host with Docker, an NVIDIA GPU/driver supporting headless
  Xorg, NvFBC, and NVENC, and the NVIDIA Container Toolkit. Docker Desktop on
  macOS can build the image under emulation but cannot qualify NVIDIA streaming.
- The driver runtime must expose the GPU, compatible user-space libraries, and
  Xorg modules `nvidia_drv.so` and `libglxserver_nvidia.so.<driver-version>`.
  The image does not install a host driver.
- Docker Compose 2.30+ for the example below, and OpenSSL to make a fresh relay
  identity. Allow inbound UDP to the host port, and forward it if the host is
  behind NAT.

Use ordinary Docker bridge networking. No host networking, extra nested user
namespaces, `--privileged`, `/dev/net/tun`, `NET_ADMIN`, or `/dev/uinput` is
needed for this streaming path. Docker still uses its normal namespaces.
PRoot Next is a separate, unprivileged app runner; running apps through it
depends on the host's ptrace and seccomp support. No Land's full app runtime,
Steam installation, Shared Storage, billing, and rental provisioning are
outside this image.

## Build and run

On the Docker host, from this checkout:

```sh
bash scripts/generate-relay-identity.sh .relay
docker compose build
docker compose up -d
docker compose logs -f shine-whale
```

Compose builds and tags
`shine-whale:ubuntu24.04-sunshine2026.516.143833-noland.2`. It selects GPU index
0 and mounts only `.relay/server` read-only. To build without Compose:

```sh
docker build --platform linux/amd64 \
  -t shine-whale:ubuntu24.04-sunshine2026.516.143833-noland.2 .
```

GitHub Actions publishes the same tag to this repository's private container
registry after the Linux image smoke checks pass. With registry access and the
relay identity generated, use the prebuilt image instead:

```sh
docker login ghcr.io
SHINE_WHALE_IMAGE=ghcr.io/felipebarroscode/shine-whale:ubuntu24.04-sunshine2026.516.143833-noland.2 \
  docker compose up -d --pull always --no-build
```

The image installs the verified Sunshine package and its runtime dependencies
at build time, including WirePlumber 0.5 for the private audio configuration.
The entrypoint installs the checked PRoot Next 0.3.11 bytes, starts the managed
desktop and Sunshine, then starts the authenticated QUIC listener. Startup
doesn't run Apt or fetch artifacts from the network.

If the Toolkit exposes user-space libraries but puts its Xorg modules outside
the standard mount locations, bind-mount the **matching driver module
directory** read-only at `/opt/nvidia-drivers/lib64` inside the container.
For example, add this under `volumes` in a local Compose override:

```yaml
- /host/path/to/matching/driver/modules:/opt/nvidia-drivers/lib64:ro
```

On a multi-GPU allocation, select one GPU at launch or set
`SHINE_WHALE_GPU_BUS_ID` to its PCI ID. The default display is 1920×1080 at
60 Hz; set `SHINE_WHALE_EDID_FILE` to the path of a read-only mounted binary
EDID to choose another display on first startup.

On a cloud container platform, use a launch mode that preserves the image
entrypoint, supplies the read-only server identity before startup, and maps
public UDP to container UDP 6240. Some Vast SSH/Jupyter templates override the
entrypoint; changing an image tag alone will not start Shine Whale there.

## Connect and pair

1. Initialize Sunshine's management login once, from the container host:

   ```sh
   docker compose exec -u noland-stream shine-whale \
     python3 -I -B /opt/shine-whale/pair.py init
   ```

2. Transfer **only `.relay/client/`** securely to the Moonlight machine. Keep
   `private-key` at `0600`. The checked-in Linux x86-64 relay can be used on
   Linux x86-64; on other supported client hosts, build a native relay:

   ```sh
   cargo build --locked --release --manifest-path network-agent/Cargo.toml \
     --features docker-relay --bin noland-docker-relay
   ```

   Run one of these and leave it open:

   ```sh
   bash scripts/connect.sh SERVER_IP:6240 /path/to/client
   # With a native build:
   bash scripts/connect.sh SERVER_IP:6240 /path/to/client \
     network-agent/target/release/noland-docker-relay
   ```

   `SERVER_IP:6240` is the **published IPv4 endpoint**. Substitute the
   mapped host port if it differs from 6240. The client relay listens only
   on its own loopback.

3. Add `127.0.0.1` manually in Moonlight. When it shows a PIN, enter it through
   the private Sunshine API:

   ```sh
   docker compose exec -u noland-stream shine-whale \
     python3 -I -B /opt/shine-whale/pair.py pin
   ```

4. Launch **Desktop** with a GameStream packet size of **1024 bytes or less**.
   No Land's Docker stream profile uses that ceiling. For native Moonlight Qt
   on Linux, close Moonlight and set `packetsize=1024` under `[General]` in
   `${XDG_CONFIG_HOME:-$HOME/.config}/Moonlight Game Streaming Project/Moonlight.conf`.
   Reopen Moonlight after saving. Other installations may store the setting
   elsewhere. Automatic LAN detection sees the loopback relay, so its default
   packet size can be too large.

The default is direct QUIC. The No Land relay source also includes client-side
Cloudflare TURN (`desktop --turn-stdin`) for authorized deployments that
already issue short-lived TURN credentials. The standalone image doesn't
provision a TURN account or need a TURN port published on the container.

## Sessions and troubleshooting

- One relay lease admits one authenticated client. Closing it ends the
  container's streaming process; `docker compose start` opens a new lease
  using the same still-valid identity. The default maximum lease is eight
  hours (`SHINE_WHALE_RELAY_SECONDS` can shorten it); generated certificates
  expire after one day. Use a new private output directory for a new identity
  and mount its server side on the next start.
- Use `docker compose stop` for a graceful stop. Stopping and starting the
  same container retains Sunshine's pairing and desktop state. Recreating the
  container starts with a fresh desktop and pairing state.
- `missing_nvidia_xorg` or a missing-module message means to check the
  injected Xorg modules and the host driver version. `session_not_ready`
  means the managed desktop never became healthy; inspect
  `/opt/noland/runtime/control/xorg.log` and `desktop.log` inside the container
  while diagnosing startup.
- Image CI checks the package version, the relay's socket smoke check, and
  offline PRoot installation on Linux. NVIDIA capture, Moonlight playback,
  and input still need a real GPU host.

## Source

The Sunshine package, checksums, X11 patches, and relay are copied from
[`no_land` `dev` at `380547e`](https://github.com/FelipeBarrosCode/no_land/commit/380547e3fbccb47d3171de481999cd7c7dc5cf8d).
See [SOURCES.md](SOURCES.md) for pins, rebuild instructions, and licensing.
