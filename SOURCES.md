# Source and artifact provenance

The No Land snapshot is
[`380547e3fbccb47d3171de481999cd7c7dc5cf8d`](https://github.com/FelipeBarrosCode/no_land/tree/380547e3fbccb47d3171de481999cd7c7dc5cf8d)
from `dev`. No Land's tracked Linux x86-64 Sunshine and relay files are copied
byte for byte. Their pins are in
[`artifacts/linux-x86_64/SHA256SUMS`](artifacts/linux-x86_64/SHA256SUMS).
The default 1080p EDID is derived from No Land's headless template.

| Component | Source |
| --- | --- |
| Sunshine `2026.516.143833+noland.2` | [Sunshine tag `v2026.516.143833`](https://github.com/LizardByte/Sunshine/tree/v2026.516.143833), commit [`14ffa6f`](https://github.com/LizardByte/Sunshine/commit/14ffa6fdaa53f7b51512be2b3d24f3939695403c), plus the files in [`sunshine/`](sunshine/). Sunshine is GPL-3.0. |
| Selkies gamepad add-ons | [Selkies 2.3.0, `17d85ae`](https://github.com/selkies-project/selkies/tree/17d85ae9b882af28f238d512124eae129dd1697a/addons), MPL-2.0; pinned and patched by `sunshine/build-selkies-gamepad.sh`. |
| No Land QUIC relay | [`network-agent/`](network-agent/) and [`network-contracts/`](network-contracts/), both MIT as declared in their original Cargo manifests; the supplied executable is the approved No Land snapshot. |
| PRoot Next 0.3.11 | [Pinned source `1a77136`](https://github.com/selkies-project/proot-next/tree/1a771365622d8596bc74406b793572ee8eeaee88) and [Linux x86-64 release asset](https://github.com/selkies-project/proot-next/releases/tag/0.3.11), MPL-2.0. The Dockerfile and installer verify the asset independently. |
| WirePlumber 0.5.8 | [Source `ac69acb`](https://github.com/PipeWire/wireplumber/tree/ac69acb3c2b7dc6d91776d5582dd0b2703bb71eb), MIT. Built in a separate stage because Ubuntu 24.04's stock version uses older policy configuration. |

## Rebuild

Sunshine's pinned package is installed from `artifacts/`; building the image
does not recompile it. To rebuild its corresponding source, use a Linux
x86-64 Ubuntu 24.04 build host with the upstream Sunshine development
dependencies, Node 22, and an NVIDIA CUDA development toolkit. Start with an
empty directory:

```sh
mkdir sunshine-build
sh sunshine/build-sunshine-x11.sh sunshine-build /absolute/path/sunshine-rebuilt.deb \
  -DCMAKE_CUDA_ARCHITECTURES=75-virtual
```

The helper resolves and checks the upstream Git commit and submodules,
downloads a checksum-pinned FFmpeg archive, applies the checked-in patches,
and builds the patched Sunshine and Selkies add-ons. The result may differ
byte for byte by toolchain; review it and its dependencies before changing the
tracked pins. The GitHub Actions workflow builds the image using the approved
package instead of substituting a local rebuild.

The native relay can be built with the locked Cargo command in the README.
The checked-in [`bootstrap/start-relay.py`](bootstrap/start-relay.py) is the
original No Land SSH supervisor for reference and testing. The standalone
entrypoint starts the same relay executable directly with mounted credentials.
