#!/bin/bash
# Waits for the X server, then runs Streamer.bot under Wine.
for _ in $(seq 1 50); do
    xdpyinfo >/dev/null 2>&1 && break
    sleep 0.2
done

cd /config/streamerbot || exit 1
# Wine opens links (e.g. Twitch/YouTube OAuth) with xdg-open -> Firefox inside the desktop
export BROWSER=firefox-esr
exec wine Streamer.bot.exe
