FROM node:lts-slim AS node
FROM golang:latest AS go
FROM docker:cli AS dockercli
FROM ghcr.io/astral-sh/uv:latest AS uv

FROM debian:trixie-slim AS downloads
RUN apt-get update && apt-get install -y --no-install-recommends curl ca-certificates
ARG TARGETARCH
COPY dev/download.sh /build/
WORKDIR /build
RUN bash download.sh "$TARGETARCH"

FROM debian:trixie-slim AS gitbuild
RUN apt-get update && apt-get install -y --no-install-recommends build-essential ca-certificates \
    libcurl4-openssl-dev libexpat1-dev libssl-dev zlib1g-dev xz-utils
ADD --checksum=sha256:f0b0bf89264b9bd2e1c640363e7529643989da76281600473c50745cd34a607f https://www.kernel.org/pub/software/scm/git/git-2.56.1.tar.xz /tmp/git.tar.xz
RUN tar xf /tmp/git.tar.xz && cd git-2.56.1 && \
    make -j4 prefix=/usr/local NO_RUST=YesPlease NO_GETTEXT=YesPlease NO_TCLTK=YesPlease DESTDIR=/out install

FROM debian:trixie-slim AS binaries
ARG TARGETARCH
WORKDIR /build
ADD https://registry.npmjs.org/agent-desktop/-/agent-desktop-1.4.1.tgz agent.tgz
RUN echo '2e0aacac1c4995a49bedc16804bd4ee732892de082509f61ee078518a080000952288341c2f1f2e356991a54cb262281d83f62820d53dcf6db2adfd33daed86b  agent.tgz' \
    | sha512sum -c - && tar xzf agent.tgz && \
    case "$TARGETARCH" in amd64) cpu=x64;; arm64) cpu=arm64;; *) exit 1;; esac && \
    mkdir /out && install package/bin/agent-desktop-linux-$cpu /out/agent-desktop && \
    install package/bin/agent-desktop-linux-clipboard-owner-linux-$cpu /out/agent-desktop-linux-clipboard-owner

FROM debian:trixie-slim
LABEL org.opencontainers.image.source="https://github.com/npv2k1/agent-desktop-sandbox"
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    ca-certificates curl tini util-linux libglib2.0-bin gsettings-desktop-schemas dbus-x11 at-spi2-core libatk-adaptor libxtst6 x11-utils xauth xvfb \
    xfwm4 xfce4-panel xfce4-settings xfdesktop4 xfce4-terminal thunar mousepad \
    fonts-dejavu-core fonts-noto-core chromium chromium-sandbox firefox-esr x11vnc novnc python3-aiohttp \
    && mkdir -p /etc/firefox/policies \
    && echo '{"policies":{"OverrideFirstRunPage":"","DontCheckDefaultBrowser":true}}' > /etc/firefox/policies/policies.json \
    && update-alternatives --set x-www-browser /usr/bin/firefox-esr \
    && rm -rf /var/lib/apt/lists/* && useradd -m -s /bin/bash -u 1000 agent \
    && install -d -o agent -g agent /workspace && mkdir -p /etc/chromium.d \
    && echo 'export CHROMIUM_FLAGS="$CHROMIUM_FLAGS --force-renderer-accessibility --no-first-run"' > /etc/chromium.d/desktop
COPY --from=binaries /out/ /usr/local/bin/
COPY --from=gitbuild /out/usr/local/ /usr/local/
COPY --from=downloads /out/bin/ /usr/local/bin/
COPY --from=downloads --chown=agent:agent /out/nvm/ /opt/nvm/
COPY --from=node /usr/local/ /usr/local/
COPY --from=go /usr/local/go/ /usr/local/go/
COPY --from=uv /uv /usr/local/bin/uv
COPY --from=dockercli /usr/local/bin/docker /usr/local/bin/docker
COPY --from=dockercli /usr/local/libexec/docker/cli-plugins/ /usr/local/libexec/docker/cli-plugins/
COPY --chmod=755 dev/install-vscode-server dev/start-sshd /usr/local/bin/
ENV NVM_DIR=/opt/nvm RUSTUP_HOME=/opt/rustup UV_PYTHON_INSTALL_DIR=/opt/python
RUN --mount=type=bind,source=dev/setup.sh,target=/setup.sh bash /setup.sh
COPY app /opt/desktop
ENV HOME=/home/agent DISPLAY=:99 ACCESSIBILITY_ENABLED=1 XDG_CURRENT_DESKTOP=XFCE
USER agent
RUN uv --system-certs venv --seed --python 3.10 --managed-python /opt/venv && uv cache clean && \
    rustup toolchain install stable --profile minimal && rustup default stable
ENV PATH="/opt/venv/bin:/usr/local/go/bin:/home/agent/.cargo/bin:/home/agent/.local/bin:${PATH}"
WORKDIR /workspace
EXPOSE 8080
HEALTHCHECK --interval=15s --timeout=5s --start-period=30s CMD python3 -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8080/health',timeout=3)"
ENTRYPOINT ["/usr/bin/tini","-g","--","bash","/opt/desktop/start.sh"]
