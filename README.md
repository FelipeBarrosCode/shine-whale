# Shine Whale

Shine Whale packages No Land's fork of LizardByte Sunshine, based on upstream
[`v2026.516.143833`](https://github.com/LizardByte/Sunshine/tree/v2026.516.143833).
It ships **Sunshine `2026.516.143833+noland.2`**, the exact patched build No Land
uses for Docker, on Ubuntu 24.04 (`linux/amd64`).

Sunshine runs in a dedicated KDE Plasma X11 desktop with NVIDIA NvFBC/NVENC
and private PipeWire audio. Keyboard and mouse use XTEST. The package also
carries the Selkies gamepad helper for compatible PRoot applications.

**Only one port is published: `6240/udp`.** The No Land QUIC relay uses mutual
TLS and exact peer-certificate pins to carry GameStream and RTSP between the
client and container loopback. The public endpoint speaks QUIC, not native
Moonlight. Sunshine's management API on `47990/tcp` stays inside the container
and is outside the relay's allowlist.

## How it works

```text
Moonlight <-> client relay (127.0.0.1) <== authenticated QUIC ==>
              Docker host UDP 6240 -> container relay -> Sunshine (127.0.0.1)
                                                           |
                                                  KDE Plasma / NVIDIA Xorg
                                                  private PipeWire audio
```

The image packages three parts of No Land's Docker streaming stack:

- **Desktop and video.** The startup script runs a headless NVIDIA Xorg display
  and a KDE Plasma session, then starts the patched Sunshine as `noland-stream`.
  Sunshine captures the display with NvFBC and encodes it with NVENC.
- **Audio.** The desktop runs its own PipeWire, WirePlumber 0.5.8, and
  `pipewire-pulse`. Apps play to the stereo virtual sink `noland`; Sunshine
  captures `noland.monitor` through a private PulseAudio-compatible Unix socket.
  The session uses 48 kHz audio and a default 512-frame quantum. No host audio
  socket, physical sound device, or additional audio port is needed.
- **Transport and app runtime.** The two relay processes carry video, audio,
  and input over the same QUIC connection. The entrypoint also installs
  PRoot Next 0.3.11 for compatible apps; the managed desktop and Sunshine run
  directly in the Docker container.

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

## 1. Set up the Docker host

Clone the `main` release branch on the Linux GPU host and generate the two
relay identities. You need access to this private GitHub repo.

```sh
git clone --branch main https://github.com/FelipeBarrosCode/shine-whale.git
cd shine-whale
bash scripts/generate-relay-identity.sh .relay
```

Keep `.relay/server/` on the host. Copy `.relay/client/` to the machine
running Moonlight during pairing. The generator refuses to overwrite an
existing output directory. Compose selects GPU index 0 and mounts only
`.relay/server/`, read-only.

### Start from the published image

GitHub Actions publishes the image to private GitHub Container Registry after
the Linux smoke checks pass. At the login prompt, use a GitHub account with
package access and a personal access token (classic) with `read:packages`.

```sh
docker login ghcr.io -u YOUR_GITHUB_USERNAME
export SHINE_WHALE_IMAGE=ghcr.io/felipebarroscode/shine-whale:ubuntu24.04-sunshine2026.516.143833-noland.2
docker compose up -d --pull always --no-build
```

### Or build from the checkout

```sh
unset SHINE_WHALE_IMAGE
docker compose up -d --build
```

Compose tags the local image `shine-whale:ubuntu24.04-sunshine2026.516.143833-noland.2`.
To build and tag it without starting a container:

```sh
docker build --platform linux/amd64 \
  -t shine-whale:ubuntu24.04-sunshine2026.516.143833-noland.2 .
```

### Check startup

```sh
docker compose ps
docker compose logs --tail=100 shine-whale
```

Wait until the service reports `healthy` before pairing. This checks the
Sunshine server-info endpoint and the UDP listener inside the container.
It does not test reachability from the Moonlight machine or verify playback.

The image installs the verified Sunshine package and its runtime dependencies
at build time, including WirePlumber 0.5 for the private audio configuration.
The entrypoint installs the checked PRoot Next 0.3.11 bytes, starts the managed
desktop and Sunshine, then starts the authenticated QUIC listener. Startup
doesn't run Apt or fetch artifacts from the network.

### GPU, display, and cloud hosts

If the Toolkit exposes user-space libraries but puts its Xorg modules outside
the standard mount locations, bind-mount the **matching driver module
directory** read-only at `/opt/nvidia-drivers/lib64` inside the container.
For example, add this under `volumes` in a local Compose override:

```yaml
- /host/path/to/matching/driver/modules:/opt/nvidia-drivers/lib64:ro
```

To select a different GPU, change `gpus.device_ids` in Compose. If you expose
multiple GPUs, set `SHINE_WHALE_GPU_BUS_ID` to the desired PCI ID in the
service's `environment` section. The default display is 1920×1080 at 60 Hz.
To use a different display on first startup, mount a binary EDID read-only
and set `SHINE_WHALE_EDID_FILE` in the service's `environment` to its path
inside the container.

On a cloud container platform, use a launch mode that preserves the image
entrypoint, supplies the read-only server identity before startup, and maps
public UDP to container UDP 6240. Some Vast SSH/Jupyter templates override the
entrypoint; changing an image tag alone will not start Shine Whale there.

## 2. Connect Moonlight and pair

1. Initialize Sunshine's management login once, from the container host:

   ```sh
   docker compose exec -u noland-stream shine-whale \
     python3 -I -B /opt/shine-whale/pair.py init
   ```

2. On the Moonlight machine, clone this repository and transfer **only
   `.relay/client/`** from the Docker host. Keep `private-key` at `0600`.
   Run the commands below from the client checkout. The checked-in Linux x86-64
   relay can be used on Linux x86-64; on other supported client hosts, build
   a native relay with Rust and Cargo:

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
  hours (set `SHINE_WHALE_RELAY_SECONDS` in the service's `environment` to
  shorten it); generated certificates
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
- If Moonlight cannot find the host, check that the client relay is still
  running, that it is pointed at the published **UDP** port, and that both
  identity directories came from the same generation.
- If the desktop streams but you hear no audio, inspect the managed audio
  server from the Docker host. `pactl` should report PipeWire and list `noland`:

  ```sh
  docker compose exec -u noland-stream \
    -e PULSE_SERVER=unix:/opt/noland/runtime/session/run/pulse/native \
    shine-whale sh -c 'pactl info && pactl list short sinks'
  ```

- Image CI checks the package version, the relay's socket smoke check, and
  offline PRoot installation on Linux. NVIDIA capture, live Moonlight audio
  and video, and input still need verification on a real GPU host.

## Repository map

| Path | What it contains |
| --- | --- |
| [`Dockerfile`](Dockerfile), [`compose.yaml`](compose.yaml) | Ubuntu image build, NVIDIA GPU selection, read-only server identity mount, and the UDP port mapping. |
| [`scripts/`](scripts/) | Container entrypoint, relay identity generator, client launcher, and private Sunshine pairing helper. |
| [`bootstrap/`](bootstrap/) | No Land's managed desktop and PRoot installers, plus the original SSH relay supervisor and its tests. The standalone entrypoint starts the relay directly. |
| [`config/`](config/) | Sunshine defaults and the virtual monitor's 1080p60 EDID. |
| [`artifacts/linux-x86_64/`](artifacts/linux-x86_64/) | The exact No Land Sunshine `.deb`, Linux x86-64 relay executable, and SHA-256 checksums. |
| [`sunshine/`](sunshine/) | Upstream Sunshine build scripts, No Land X11 and capture patches, and Selkies input integration. |
| [`network-agent/`](network-agent/), [`network-contracts/`](network-contracts/) | Locked Rust sources for the relay, including the GameStream service allowlist and packet limits. |
| [`.github/workflows/image.yml`](.github/workflows/image.yml) | Image build, smoke tests, and publication to GitHub Container Registry. |

## Source

The Sunshine package, checksums, X11 patches, and relay are copied from
[`no_land` `dev` at `380547e`](https://github.com/FelipeBarrosCode/no_land/commit/380547e3fbccb47d3171de481999cd7c7dc5cf8d).
See [SOURCES.md](SOURCES.md) for pins, rebuild instructions, and licensing.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) for reporting bugs, submitting pull
requests, and running checks. [@FelipeBarrosCode](https://github.com/FelipeBarrosCode)
maintains the repository. Open contribution PRs against `dev`; `main` is
reserved for releases promoted by the maintainer from Shine Whale's `dev`.
