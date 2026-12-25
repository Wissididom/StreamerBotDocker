#!/bin/bash
# Build-time only: creates the Wine prefix with .NET 4.8 & co.
# Each step is flushed with "wineserver -w" before the next starts, and the
# whole thing is retried from a fresh prefix if a step fails.
# NOTE: if winetricks reports "dotnet40 ... exit status 236 - newer version
# detected", the real cause is usually too little free disk space (the .NET
# installer needs ~2 GB on C:\ during the build): free space, then rebuild.
set -u
for attempt in 1 2 3; do
    echo "=== Building Wine prefix, attempt $attempt ==="
    rm -rf "${WINEPREFIX:?}"/* 2>/dev/null
    if xvfb-run -a sh -c '
        set -e
        wineboot --init;                       wineserver -w
        winetricks -q --unattended remove_mono; wineserver -w
        winetricks -q --unattended dotnet48;    wineserver -w
        winetricks -q --unattended d3dcompiler_47 corefonts; wineserver -w
    '; then
        echo "=== Wine prefix ready ==="
        exit 0
    fi
    wineserver -k 2>/dev/null
    sleep 2
done
echo "=== Wine prefix build failed after 3 attempts ===" >&2
exit 1
