# System architecture

This document describes the deployed design of the homelab.
The host `home-nas-server-01` runs TrueNAS SCALE.
Portainer manages the Docker Compose stacks on the host.
The Compose files in this repository are source copies only.
Do not edit a deployed stack from this repository.
The [TrueNAS deployment guide](https://github.com/ducnm0711/homelab/blob/main/hosts/home-nas-server-01/stacks/README.md) gives the deployment steps.

## Access design

Two separate Tailscale paths give remote access.
No port forwarding on the home router exposes these applications.
A client without a Tailscale connection cannot reach either path.

### Management path

The native Tailscale app runs on the TrueNAS host.
The app gives access to the TrueNAS web interface and SSH.
The management host name is `home-nas-server-01.akita-beaufort.ts.net`.
The certificate script renews the web interface certificate.
See [Management SSL](ssl.md) for the renewal steps.

### Application path

Traefik is the network anchor for the application path.
The Tailscale sidecar joins the Traefik network namespace.
The sidecar uses `network_mode: "service:00-traefik"`.
The shared network stack exposes Traefik on the tailnet.
The application host name is `home-media.akita-beaufort.ts.net`.
Traefik routes each application by path on that host name.
The same sidecar node also hosts one Tailscale service.
The service name is `svc:home-finance`.
The service host name is `home-finance.akita-beaufort.ts.net`.
The sidecar device carries the tag `tag:homelab`.
Traefik serves Actual Budget at the root of the service host name.
Authelia protects most routes as a forward-auth gate.
Jellyfin uses the SSO Authentication plugin for sign-in.
Portainer uses Authelia as a custom OAuth provider.
See [SSO setup](sso.md) for the mechanism table and the setup steps.

```text
Remote client
  |
  v
Tailscale network
  |
  +-- Management: native Tailscale app --> TrueNAS web interface and SSH
  |
  +-- Applications: Tailscale sidecar --> Traefik --> Authelia --> service
                                                   |
                                                   +-- /           Homepage
                                                   +-- /auth       Authelia portal
                                                   +-- /jellyfin   Jellyfin
                                                   +-- /radarr     Radarr
                                                   +-- /sonarr     Sonarr
                                                   +-- /bazarr     Bazarr
                                                   +-- /qbittorrent qBittorrent
                                                   +-- /portainer/ Portainer
                                                   +-- home-finance  Actual Budget (service host name)
```

## Layers

- Layer 0 is TrueNAS SCALE with ZFS storage.
- Layer 1 is host control with the native Tailscale app and Portainer.
- Layer 2 is traffic management with Traefik, the Tailscale sidecar, and Authelia.
- Layer 3 is the application workloads in the Compose stacks.

A failure in the Docker runtime does not affect the management path.
The TrueNAS web interface stays available on the management path.
Keep two Tailscale nodes by design.
The native app node is the management path.
The sidecar node is the application path.
Do not merge the paths into one node.
A merged node makes remote management depend on the Docker runtime.
A merged node also needs the `home-nas-server-01` name.
The native node owns that name.

## Stacks

| Stack | Contents | Reference |
| --- | --- | --- |
| `00-vpn-stack` | Traefik, Tailscale sidecar, and Homepage | [`00-vpn-stack/compose.yaml`](https://github.com/ducnm0711/homelab/blob/main/hosts/home-nas-server-01/stacks/00-vpn-stack/compose.yaml) |
| `01-media-stack` | Jellyfin, Radarr, Sonarr, Bazarr, Prowlarr, qBittorrent, and Byparr | [Media stack](media-stack.md) |
| `02-auth-stack` | Authelia forward authentication and OIDC | [`02-auth-stack/compose.yaml`](https://github.com/ducnm0711/homelab/blob/main/hosts/home-nas-server-01/stacks/02-auth-stack/compose.yaml) |
| `06-agents` | 9router, Speaches, and Hermes Agent | [`06-agents/compose.yaml`](https://github.com/ducnm0711/homelab/blob/main/hosts/home-nas-server-01/stacks/06-agents/compose.yaml) |
| `08-finance` | Actual Budget, PocketBase, and `actual-mcp` | [`08-finance/compose.yaml`](https://github.com/ducnm0711/homelab/blob/main/hosts/home-nas-server-01/stacks/08-finance/compose.yaml) |
| Portainer custom app | Portainer CE for stack management | [`portainer.yaml`](https://github.com/ducnm0711/homelab/blob/main/hosts/home-nas-server-01/stacks/portainer.yaml) |

The VPN stack defines the external Docker network `proxy`.
Traefik uses Docker labels on the `proxy` network.
Each application joins the `proxy` network.
Each application documents the internal port with `expose`.
Traefik uses the `loadbalancer.server.port` label for the target port.

## Traffic flow

1. The client connects to the application tailnet with Tailscale.
2. Tailscale delivers the request to the Traefik network namespace.
3. Traefik matches the host name and the path prefix.
4. Authelia checks the session for a protected route.
5. Traefik strips the path prefix when the service requires a root path.
6. Traefik sends the request to the service on the `proxy` network.

Prowlarr has no Traefik route and stays on the LAN.
Byparr has no Traefik route.
See [Media stack](media-stack.md) for the full service list.

## Network and storage

The underlay network is in [Network](network.md).
That document is the source of truth for VLANs and addressing.
The storage pools are in [Storage pools](storage.md).
Application configuration sits under `/mnt/fast/app/<service>`.
Movies sit on `/mnt/media-01`.
Series sit on `/mnt/media-02`.

## Port policy

The deployment guide defines the port policy for the stacks.
Traefik owns ports `80` and `443` in the Tailscale namespace.
qBittorrent may publish port `6881` for torrent peers.
Portainer may publish port `9000` for break-glass access only.
Remove the Portainer port mapping after each break-glass repair.
The media Compose file also publishes LAN host ports for its services.
See [Media stack](media-stack.md) for that list.

## Related documents

- [Network](network.md)
- [Storage pools](storage.md)
- [Media stack](media-stack.md)
- [Media rules](media-rules.md)
- [Management SSL](ssl.md)
- [SSO setup](sso.md)
- [Document index](../index.md)
- [TrueNAS deployment guide](https://github.com/ducnm0711/homelab/blob/main/hosts/home-nas-server-01/stacks/README.md)
