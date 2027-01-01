# Streamer.bot in Docker (browser UI)

> [!WARNING]
> **This project is archived and no longer maintained.**
> Use [Streamerbot/docker](https://github.com/Streamerbot/docker) instead, which is maintained by a member of the
> Streamer.bot team. See [Migrating](#migrating-to-streamerbotdocker) to take your settings with you.

## Migrating to Streamerbot/docker

1. Stop this container with `docker compose down`, and keep a copy of `./config/streamerbot`.
2. In a new folder, download the new compose file:

   ```bash
   curl -fsSLO https://raw.githubusercontent.com/Streamerbot/docker/main/compose.yml
   ```

3. Next to it, create `compose.override.yml` to import your existing data:

   ```yaml
   services:
     streamerbot:
       volumes:
         - /path/to/StreamerBotDocker/config/streamerbot/data:/seed:ro
   ```

4. Run `docker compose up -d`. Files are only copied if they don't exist yet, so do this on the **first** start.
   Once your actions and settings are there, delete `compose.override.yml` and run `docker compose up -d` again.

Good to know:

- You may have to log in to Twitch, YouTube and Kick again.
- If your `./config` files don't belong to user ID 1000, the new container may not be able to read them.
- The new compose file publishes the web UI and the WebSocket server, but not the HTTP (7474) and UDP (4242) servers.
  It also doesn't set up `host.docker.internal`, which you need on Linux to reach OBS on the host.
  Add these to `compose.override.yml` if you use them.
- The web UI and WebSocket server get generated passwords by default, shown in `docker compose logs`.
- There is no sound output.

---

The original documentation follows, for reference only.

Run [Streamer.bot](https://streamer.bot) on Linux, or anywhere Docker runs, and use it from a web browser.
You don't need to set up Wine, winetricks or .NET on the host.

> Streamer.bot is a Windows/.NET Framework app, so Wine still runs it, but only **inside** the container.
> The image comes with Wine, .NET 4.8, the fonts and WebView2 already installed. Streamer.bot itself treats Linux as *experimental*.

## How it works

```
Browser ──http:6080──► noVNC ──► TigerVNC (virtual desktop) ──► Wine ──► Streamer.bot.exe
```

- The Wine prefix (`dotnet48`, `d3dcompiler_47`, `corefonts`, WebView2) is built **once at image build time**.
  The container copies it to `./config/prefix` the first time it starts.
- Streamer.bot is **downloaded on first start** from the official release API to `./config/streamerbot`.
  It is never baked into the image. After that, its built-in updater works as usual.
- Firefox runs inside the virtual desktop, so the Twitch/YouTube/Kick login pop-ups work.

## Quick start

```bash
# edit VNC_PASSWORD (and PUID/PGID = output of `id -u` / `id -g`) in docker-compose.yml first
docker compose up -d --build
```

Open **http://localhost:6080**. The desktop scales to fit your browser window.

**Requirements:** about 10 GB free disk space for the build (the finished image is about 7 GB).
If there isn't enough space, the .NET installer fails with a misleading "newer version detected" message.

The first build takes about 10–20 minutes, mostly for installing .NET 4.8. The first start also takes a little longer
because it copies the prefix and downloads Streamer.bot.

## Ports and networking

| Port | What |
|---|---|
| 6080/tcp | Web UI (noVNC) |
| 8080/tcp | Streamer.bot WebSocket server |
| 7474/tcp | Streamer.bot HTTP server |
| 4242/udp | Streamer.bot UDP server |

- **Streamer.bot's servers listen on `127.0.0.1` by default.** To reach them through the published ports,
  set the address to `0.0.0.0` in *Servers/Clients* inside Streamer.bot.
- **OBS on the same machine:** connect to `host.docker.internal:4455` instead of `127.0.0.1:4455`.
- **Linux shortcut:** uncomment `network_mode: host` (and remove `ports`/`extra_hosts`).
  Then everything behaves like a normal install: OBS is at `127.0.0.1`, and you don't need to change any bind address.

## Configuration

| Variable | Default | |
|---|---|---|
| `VNC_PASSWORD` | *(empty)* | Password for the web UI. **Set it**, especially if the port can be reached from other machines. |
| `VNC_RESOLUTION` | `1600x900` | Starting desktop size. noVNC resizes it to fit the browser. |
| `PUID` / `PGID` | `1000` | Owner of the files in `./config`. |
| `SB_VERSION` | `latest` | Version to download on **first** install, e.g. `1.0.7`. |
| `WEB_PORT` | `6080` | Port of the web UI inside the container. Useful with `network_mode: host`. |
| `VNC_PORT` | `5937` | Internal VNC port (bound to localhost only). |

Build args: `WINE_BRANCH` (`devel` by default, also `stable`/`staging`) and `INSTALL_WEBVIEW2` (`true`).

## Data, backups, updates

- Everything lives in `./config`. Back up `./config/streamerbot` to save your actions and settings.
- **Update Streamer.bot:** use its built-in updater, or delete `./config/streamerbot/Streamer.bot.exe`
  (your data stays) and restart the container.
- **Rebuild the Wine prefix** after a new image: `docker compose down`, then `rm -rf ./config/prefix`, then `docker compose up -d`.

## Audio

The container has no sound by default. To hear *Play Sound* actions on the host, uncomment the PulseAudio/PipeWire
lines in `docker-compose.yml`.

## Troubleshooting

- `docker compose logs -f` shows the Wine and Streamer.bot output.
- If you close Streamer.bot, it restarts automatically.
- Crashes involving `UIAutomationCore.dll` are a known Wine issue in Streamer.bot 1.0.5 and later. See the
  [Streamer.bot Linux docs](https://docs.streamer.bot/get-started/installation/linux).
