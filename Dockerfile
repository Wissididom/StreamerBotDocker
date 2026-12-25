# Streamer.bot in a browser: Wine + TigerVNC + noVNC, all inside the container.
FROM debian:trixie-slim

ARG DEBIAN_FRONTEND=noninteractive
# WineHQ branch: stable | devel | staging  (Streamer.bot recommends Wine >= 11.9)
ARG WINE_BRANCH=devel
# Install the Microsoft Edge WebView2 runtime into the prefix (same as the official Linux installer)
ARG INSTALL_WEBVIEW2=true
ARG WEBVIEW2_URL=https://github.com/aedancullen/webview2-evergreen-standalone-installer-archive/releases/download/109.0.1518.78/MicrosoftEdgeWebView2RuntimeInstallerX64.exe

ENV LANG=C.UTF-8 \
    LC_ALL=C.UTF-8 \
    WINEARCH=win64 \
    WINEDEBUG=-all \
    WINEDLLOVERRIDES="mscoree,mshtml=" \
    PREFIX_TEMPLATE=/opt/wineprefix-template

# --- Base packages, VNC stack, browser for OAuth logins -----------------------
RUN dpkg --add-architecture i386 \
 && apt-get update \
 && apt-get install -y --no-install-recommends \
      ca-certificates curl wget gnupg unzip cabextract xz-utils procps \
      tigervnc-standalone-server tigervnc-tools novnc python3-websockify \
      openbox xvfb xauth x11-utils xdg-utils \
      firefox-esr fonts-dejavu fonts-liberation \
      supervisor gosu tini \
 && mkdir -pm755 /etc/apt/keyrings \
 && wget -qO /etc/apt/keyrings/winehq-archive.key https://dl.winehq.org/wine-builds/winehq.key \
 && wget -qNP /etc/apt/sources.list.d/ https://dl.winehq.org/wine-builds/debian/dists/trixie/winehq-trixie.sources \
 && apt-get update \
 && apt-get install -y --install-recommends winehq-${WINE_BRANCH} \
 && wget -qO /usr/local/bin/winetricks https://raw.githubusercontent.com/Winetricks/winetricks/master/src/winetricks \
 && chmod +x /usr/local/bin/winetricks \
 && rm -rf /var/lib/apt/lists/*

# --- Unprivileged user (UID/GID can be remapped at runtime via PUID/PGID) -----
RUN groupadd -g 1000 sb && useradd -m -u 1000 -g 1000 -s /bin/bash sb \
 && mkdir -p "$PREFIX_TEMPLATE" /config && chown sb:sb "$PREFIX_TEMPLATE" /config

# --- Build the Wine prefix once, at image build time --------------------------
# (dotnet48 takes a while; this is the slow layer)
COPY --chmod=755 rootfs/usr/local/bin/build-prefix.sh /usr/local/bin/build-prefix.sh
USER sb
ENV WINEPREFIX=$PREFIX_TEMPLATE
RUN build-prefix.sh && rm -rf "$HOME/.cache/winetricks" /tmp/.X*

# WebView2 leaves background services (Edge updater) running, so never "wineserver -w"
# here: give the installer a time limit, then shut the prefix down with "wineserver -k".
RUN if [ "$INSTALL_WEBVIEW2" = "true" ]; then \
      wget -qO /tmp/webview2.exe "$WEBVIEW2_URL" \
      && xvfb-run -a sh -c 'timeout 600 wine /tmp/webview2.exe /silent /install; sleep 5; wineserver -k; true' \
      && rm -f /tmp/webview2.exe \
      && if ls -d "$WINEPREFIX"/drive_c/Program\ Files*/Microsoft/EdgeWebView/Application/*/ >/dev/null 2>&1; \
         then echo "WebView2 installed"; else echo "WARNING: WebView2 not installed, continuing"; fi; \
    fi \
 && rm -rf /tmp/.X*

# No GPU in the container: force WPF software rendering, avoids blank/black windows
RUN xvfb-run -a sh -c 'wine reg add "HKCU\\Software\\Microsoft\\Avalon.Graphics" /v DisableHWAcceleration /t REG_DWORD /d 1 /f; wineserver -k; true' \
 && rm -rf "$HOME/.cache" /tmp/.X* "$PREFIX_TEMPLATE/drive_c/users/sb/Temp/"*

USER root
COPY rootfs/ /
# Openbox: no extra window frame around Streamer.bot (it draws its own), main window
# maximized at 0,0 (fills the browser tab), Wine's tray window (explorer.exe) kept behind it
RUN sed -i 's#<applications>#<applications>\n  <application class="streamer.bot.exe"><decor>no</decor></application>\n  <application class="streamer.bot.exe" title="Streamer.bot - *"><position force="yes"><x>0</x><y>0</y></position><maximized>yes</maximized></application>\n  <application class="explorer.exe"><decor>no</decor><layer>below</layer></application>#' /etc/xdg/openbox/rc.xml \
 && grep -q 'class="streamer.bot.exe"' /etc/xdg/openbox/rc.xml
RUN chmod +x /usr/local/bin/*.sh \
 && printf '<!DOCTYPE html><meta http-equiv="refresh" content="0; url=vnc.html?autoconnect=1&resize=remote&reconnect=1&path=websockify">\n' \
      > /usr/share/novnc/index.html

# WINEDLLOVERRIDES above only keeps wineboot from installing Mono/Gecko during the
# build. It must be cleared at runtime, otherwise mscoree (the .NET loader) is disabled.
ENV WINEPREFIX=/config/prefix \
    WINEDLLOVERRIDES= \
    DISPLAY=:37 \
    XAUTHORITY=/home/sb/.Xauthority \
    PUID=1000 PGID=1000 \
    SB_VERSION=latest \
    VNC_RESOLUTION=1600x900 \
    VNC_PASSWORD= \
    WEB_PORT=6080 \
    VNC_PORT=5937

VOLUME /config
# 6080 = web UI (noVNC) | 8080 = SB WebSocket server | 7474 = SB HTTP server | 4242/udp = SB UDP server
EXPOSE 6080 8080 7474 4242/udp

HEALTHCHECK --interval=30s --timeout=5s --start-period=60s \
  CMD curl -fs "http://127.0.0.1:$WEB_PORT/" >/dev/null || exit 1

ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/entrypoint.sh"]
