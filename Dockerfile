ARG UBUNTU=ubuntu:24.04@sha256:b7521181b30c566b297c6b60a0a59124213353c05552c67c76285ffef2866486

# Noble ships WirePlumber 0.4; the copied No Land session uses 0.5 profiles.
FROM ${UBUNTU} AS wireplumber
RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends \
        build-essential ca-certificates curl libglib2.0-dev liblua5.4-dev libpipewire-0.3-dev \
        meson ninja-build pkg-config; \
    curl --fail --silent --show-error --location --max-time 60 \
        --proto '=https' --proto-redir '=https' -o /tmp/wireplumber.tar.gz \
        https://codeload.github.com/PipeWire/wireplumber/tar.gz/ac69acb3c2b7dc6d91776d5582dd0b2703bb71eb; \
    printf '%s  %s\n' c7b15616126d2bfd694719142c60827564b22a77b0abf5d6271b3625bbbc23e6 \
        /tmp/wireplumber.tar.gz | sha256sum -c -; \
    mkdir /tmp/source; \
    tar -xzf /tmp/wireplumber.tar.gz -C /tmp/source --strip-components=1; \
    meson setup /tmp/build /tmp/source --prefix=/usr --libdir=lib/x86_64-linux-gnu \
        -Dbuildtype=release -Dstrip=true -Dsystem-lua=true -Dsystem-lua-version=5.4 \
        -Dintrospection=disabled -Ddoc=disabled -Dsystemd=disabled -Delogind=disabled \
        -Dtests=false; \
    meson compile -C /tmp/build; \
    DESTDIR=/stage meson install -C /tmp/build

FROM ${UBUNTU}

LABEL org.opencontainers.image.title="Shine Whale" \
      org.opencontainers.image.description="No Land's patched Sunshine desktop and single-port QUIC relay" \
      org.opencontainers.image.version="2026.516.143833+noland.2" \
      org.opencontainers.image.source="https://github.com/FelipeBarrosCode/shine-whale"

ENV NVIDIA_VISIBLE_DEVICES=all \
    NVIDIA_DRIVER_CAPABILITIES=compute,utility,graphics,video,display

COPY artifacts/linux-x86_64/ /opt/shine-whale/artifacts/
RUN set -eux; \
    test "$(dpkg --print-architecture)" = amd64; \
    cd /opt/shine-whale/artifacts; \
    sha256sum -c SHA256SUMS; \
    test "$(dpkg-deb -f noland-sunshine-x11-fixed.deb Version)" = 2026.516.143833+noland.2; \
    DEBIAN_FRONTEND=noninteractive apt-get update; \
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        alsa-utils ca-certificates curl dbus-daemon dbus-x11 iproute2 \
        kwin-x11 libkf5config-bin libglx0 libgl1 liblua5.4-0 libopengl0 \
        pipewire pipewire-pulse plasma-desktop plasma-workspace pulseaudio-utils \
        python3 shared-mime-info supervisor \
        x11-utils x11-xserver-utils xauth xdg-utils xserver-xorg-core \
        ./noland-sunshine-x11-fixed.deb; \
    install -D -m 0755 noland-docker-relay-diagnostics /opt/noland/docker-relay/noland-docker-relay; \
    /opt/noland/docker-relay/noland-docker-relay --check-runtime; \
    curl --fail --silent --show-error --location --max-time 120 \
        --max-filesize 7387560 --proto '=https' --proto-redir '=https' \
        --output proot-x86_64 \
        https://github.com/selkies-project/proot-next/releases/download/0.3.11/proot-x86_64; \
    printf '%s  %s\n' e3885742b77e3ebe6cf7fa8919d925fc3d33433b3b7d495a4ba4f0ec7ab6e93f proot-x86_64 \
        | sha256sum -c -; \
    rm -rf /var/lib/apt/lists/*

COPY --from=wireplumber /stage/usr/ /usr/
RUN ldconfig && wireplumber --version | grep -F '0.5.8'
COPY bootstrap/install-proot-next.py bootstrap/startup-sunshine-x11.py /opt/shine-whale/bootstrap/
COPY config/ /opt/shine-whale/config/
COPY --chmod=0755 scripts/entrypoint.sh /usr/local/bin/shine-whale
COPY scripts/pair.py /opt/shine-whale/pair.py

EXPOSE 6240/udp
HEALTHCHECK --interval=10s --timeout=5s --start-period=75s \
    CMD curl -fsS --max-time 3 http://127.0.0.1:47989/serverinfo >/dev/null \
        && ss -H -lun 'sport = :6240' | grep -q .
ENTRYPOINT ["/usr/local/bin/shine-whale"]
