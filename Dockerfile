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
    ca-certificates tini util-linux libglib2.0-bin gsettings-desktop-schemas dbus-x11 at-spi2-core libatk-adaptor libxtst6 x11-utils xauth xvfb \
    xfwm4 xfce4-panel xfce4-settings xfdesktop4 xfce4-terminal thunar mousepad \
    fonts-dejavu-core fonts-noto-core chromium chromium-sandbox firefox-esr x11vnc novnc python3-aiohttp \
    && mkdir -p /etc/firefox/policies \
    && echo '{"policies":{"OverrideFirstRunPage":"","DontCheckDefaultBrowser":true}}' > /etc/firefox/policies/policies.json \
    && update-alternatives --set x-www-browser /usr/bin/firefox-esr \
    && rm -rf /var/lib/apt/lists/* && useradd -m -s /bin/bash -u 1000 agent \
    && install -d -o agent -g agent /workspace && mkdir -p /etc/chromium.d \
    && echo 'export CHROMIUM_FLAGS="$CHROMIUM_FLAGS --force-renderer-accessibility --no-first-run"' > /etc/chromium.d/desktop
COPY --from=binaries /out/ /usr/local/bin/
COPY app /opt/desktop
ENV HOME=/home/agent DISPLAY=:99 ACCESSIBILITY_ENABLED=1 XDG_CURRENT_DESKTOP=XFCE
USER agent
WORKDIR /workspace
EXPOSE 8080
HEALTHCHECK --interval=15s --timeout=5s --start-period=30s CMD python3 -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8080/health',timeout=3)"
ENTRYPOINT ["/usr/bin/tini","-g","--","bash","/opt/desktop/start.sh"]
