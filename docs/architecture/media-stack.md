# Media stack architecture

This document describes the media stack on `home-nas-server-01`.
The stack runs Docker Compose through Portainer on TrueNAS SCALE.
Traefik and Tailscale provide HTTPS routes for the user applications.
An Alpine init service repairs Jellyfin cache ownership before Jellyfin starts.
Naming, cleanup, and subtitle rules are in [Media rules](media-rules.md).
The deployment steps are in the [TrueNAS deployment guide](https://github.com/ducnm0711/homelab/blob/main/hosts/home-nas-server-01/stacks/README.md).

## Services

| Compose service | Image | Role | Access |
| --- | --- | --- | --- |
| `00-permissions-fix` | `alpine:3.24.3` | Repairs Jellyfin transcode ownership | No route |
| `01-byparr` | `ghcr.io/thephaseless/byparr:3.1.1` | FlareSolverr-compatible API | Host port 8191, no Traefik route |
| `01-qbittorrent` | `lscr.io/linuxserver/qbittorrent:5.3.1` | Download client | Tailnet `/qbittorrent`, host ports 8080 and 6881 |
| `02-prowlarr` | `lscr.io/linuxserver/prowlarr:3.1.0` | Indexer manager | LAN only, host port 9696 |
| `03-radarr` | `lscr.io/linuxserver/radarr:7.0.3` | Movie automation | Tailnet `/radarr`, host port 7878 |
| `03-sonarr` | `lscr.io/linuxserver/sonarr:4.0.20` | Series automation | Tailnet `/sonarr`, host port 8989 |
| `04-bazarr` | `lscr.io/linuxserver/bazarr:1.6.2` | Subtitle automation | Tailnet `/bazarr`, host port 6767 |
| `04-jellyfin` | `jellyfin/jellyfin:12.3` | Media server | Tailnet `/jellyfin`, host port 8096 |

Traefik runs in the separate [`00-vpn-stack`](https://github.com/ducnm0711/homelab/tree/main/hosts/home-nas-server-01/stacks/00-vpn-stack).
The media stack joins the external `proxy` network from that stack.
Authelia protects the Traefik routes for Radarr, Sonarr, Bazarr, and qBittorrent.
Jellyfin uses the SSO Authentication plugin instead of the Authelia router middleware.
See the deployment guide for the Authelia and Jellyfin SSO steps.

## Network exposure

The Compose file publishes a host port for each user service.
The host ports give LAN access to Prowlarr and qBittorrent.
The host ports also give direct LAN access to the other user services.
Traefik routes the services in the table below through Tailscale.
Prowlarr has no Traefik route.
Byparr has no Traefik route.
The permissions fix service has no route and no host port.

| Service | Traefik route | Host ports |
| --- | --- | --- |
| Jellyfin | `/jellyfin` | `8096` |
| Radarr | `/radarr` | `7878` |
| Sonarr | `/sonarr` | `8989` |
| Bazarr | `/bazarr` | `6767` |
| qBittorrent | `/qbittorrent` | `8080`, `6881/tcp`, `6881/udp` |
| Prowlarr | None, LAN only | `9696` |
| Byparr | None | `8191` |

qBittorrent uses port `6881` for torrent peers.
The other host ports serve the LAN side of each application.

## Startup order

Only one hard dependency exists in the Compose file.
Jellyfin starts only after `00-permissions-fix` completes successfully.
The transcode cache must have UID and GID `568` before Jellyfin writes to the cache.
All other dependencies use the `service_started` condition.
A `service_started` dependency sets a start preference only.
The applications retry peer connections after start.
Correct operation does not depend on the start preference.

```text
00-permissions-fix --> 04-jellyfin   (hard: service_completed_successfully)

01-byparr -----------+
01-qbittorrent ------+--> 02-prowlarr
                     |
01-qbittorrent ------+
02-prowlarr ---------+--> 03-radarr ---+
                     |                 |
01-qbittorrent ------+                 +--> 04-bazarr
                     |                 |
02-prowlarr ---------+--> 03-sonarr ---+
                     |
03-radarr -----------+--> 04-jellyfin
03-sonarr -----------+
```

| From | To | Type | Reason |
| --- | --- | --- | --- |
| `00-permissions-fix` | `04-jellyfin` | Hard | Jellyfin needs correct transcode cache ownership |
| `01-byparr` | `02-prowlarr` | Start preference | Prowlarr uses Byparr after start |
| `01-qbittorrent` | `02-prowlarr` | Start preference | Prowlarr connects to qBittorrent after start |
| `01-qbittorrent` | `03-radarr` | Start preference | Radarr sends download jobs to qBittorrent |
| `02-prowlarr` | `03-radarr` | Start preference | Radarr pulls indexers from Prowlarr |
| `01-qbittorrent` | `03-sonarr` | Start preference | Sonarr sends download jobs to qBittorrent |
| `02-prowlarr` | `03-sonarr` | Start preference | Sonarr pulls indexers from Prowlarr |
| `03-radarr` | `04-bazarr` | Start preference | Bazarr reads the Radarr library |
| `03-sonarr` | `04-bazarr` | Start preference | Bazarr reads the Sonarr library |
| `03-radarr` | `04-jellyfin` | Start preference | Jellyfin scans the library after import |
| `03-sonarr` | `04-jellyfin` | Start preference | Jellyfin scans the library after import |

## Data flow

Jellyfin reads media from the datasets on the NAS host.
Radarr and Sonarr import media into the same datasets.
The import uses hardlinks when the paths share one file system.
Bazarr reads the Radarr and Sonarr libraries for subtitle matching.
qBittorrent stores downloads on the media pools.
The cleanup sequence is in [Media rules](media-rules.md).

## Storage paths

| Host path | Container path | Content |
| --- | --- | --- |
| `/mnt/fast/app/<service>` | `/config` | Service configuration |
| `/mnt/media-01` | `/movies` | Movies |
| `/mnt/media-02` | `/series` | Series |

The services use UID and GID `568`.
The deployment guide gives the directory creation steps.
Create the host directories before the first deployment.

## Stack summary

- Host: `home-nas-server-01` with TrueNAS SCALE.
- Deployment: Portainer with Docker Compose.
- Media server: Jellyfin `12.3`.
- Proxy host: `home-media.akita-beaufort.ts.net`.
- Proxy: Traefik `v3.8.0` with Tailscale TLS certificates.
- Compose file: [`01-media-stack/compose.yaml`](https://github.com/ducnm0711/homelab/blob/main/hosts/home-nas-server-01/stacks/01-media-stack/compose.yaml).

## Related documents

- [Media rules](media-rules.md)
- [Storage pools](storage.md)
- [System architecture](index.md)
- [TrueNAS deployment guide](https://github.com/ducnm0711/homelab/blob/main/hosts/home-nas-server-01/stacks/README.md)
