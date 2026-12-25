#!/bin/bash
set -euo pipefail

log() { echo "[entrypoint] $*"; }

# --- Remap the runtime user to PUID/PGID so files in /config match the host ---
if [ "$(id -g sb)" != "$PGID" ]; then groupmod -o -g "$PGID" sb; fi
if [ "$(id -u sb)" != "$PUID" ]; then usermod -o -u "$PUID" sb; fi
chown sb:sb /config /home/sb

as_sb() { gosu sb env HOME=/home/sb WINEPREFIX="$WINEPREFIX" "$@"; }

# --- Wine prefix: seeded from the image on first start, then persisted --------
if [ ! -f "$WINEPREFIX/system.reg" ]; then
    log "Seeding Wine prefix into $WINEPREFIX (first start, takes a moment)..."
    rm -rf "$WINEPREFIX"
    cp -a "$PREFIX_TEMPLATE" "$WINEPREFIX"
    chown -R sb:sb "$WINEPREFIX"
elif [ "$(stat -c %u "$WINEPREFIX")" != "$PUID" ]; then
    log "Fixing ownership of $WINEPREFIX for UID $PUID..."
    chown -R sb:sb "$WINEPREFIX"
fi

# --- Streamer.bot itself: downloaded on first start, never baked into the image
SB_DIR=/config/streamerbot
if [ ! -f "$SB_DIR/Streamer.bot.exe" ]; then
    log "Downloading Streamer.bot ($SB_VERSION)..."
    tmp=$(mktemp -d)
    curl -fL --retry 3 -o "$tmp/sb.zip" "https://streamer.bot/api/releases/streamer.bot/${SB_VERSION}/download"
    mkdir -p "$SB_DIR"
    unzip -q -o "$tmp/sb.zip" -d "$SB_DIR"
    rm -rf "$tmp"
    # Some releases ship inside a sub-folder; flatten it
    if [ ! -f "$SB_DIR/Streamer.bot.exe" ]; then
        exe=$(find "$SB_DIR" -maxdepth 3 -name Streamer.bot.exe | head -n1)
        [ -n "$exe" ] && mv "$(dirname "$exe")"/* "$SB_DIR"/
    fi
    chown -R sb:sb "$SB_DIR"
    log "Streamer.bot installed to $SB_DIR"
fi
[ "$(stat -c %u "$SB_DIR")" = "$PUID" ] || chown -R sb:sb "$SB_DIR"

# --- VNC authentication (optional) -------------------------------------------
mkdir -p /home/sb/.vnc && chown sb:sb /home/sb/.vnc
if [ -n "${VNC_PASSWORD:-}" ]; then
    echo "$VNC_PASSWORD" | as_sb vncpasswd -f > /home/sb/.vnc/passwd
    chown sb:sb /home/sb/.vnc/passwd && chmod 600 /home/sb/.vnc/passwd
    export VNC_SECURITY="-SecurityTypes VncAuth -PasswordFile /home/sb/.vnc/passwd"
else
    log "WARNING: VNC_PASSWORD is empty, the web UI is not password protected."
    export VNC_SECURITY="-SecurityTypes None"
fi

# --- X authentication: only processes with this cookie may use the display ---
rm -f "$XAUTHORITY"
as_sb env XAUTHORITY="$XAUTHORITY" xauth -q add "$DISPLAY" . "$(mcookie)"
chmod 600 "$XAUTHORITY"

n=${DISPLAY#:}; rm -f "/tmp/.X${n}-lock" "/tmp/.X11-unix/X${n}"
exec /usr/bin/supervisord -n -c /etc/supervisor/streamerbot.conf
