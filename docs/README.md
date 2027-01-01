# Documentation index

This index lists the documents in the `docs/` folder.
The status column gives the state of each document.
Deployed documents describe the current homelab.
Planned documents describe work before deployment.
Superseded documents stay as historical records only.

| Document | Status | Contents |
| --- | --- | --- |
| [System architecture](architecture/README.md) | Deployed | Access design, layers, stacks, and traffic flow |
| [Network](architecture/network.md) | Deployed | Edge, VLANs, addressing, Wi-Fi, and firewall |
| [Storage pools](architecture/storage.md) | Deployed | ZFS pools on `home-nas-server-01` |
| [Media stack](architecture/media-stack.md) | Deployed | Media services, routes, ports, and startup order |
| [Media rules](architecture/media-rules.md) | Deployed | File naming, download cleanup, and subtitle rules |
| [Management SSL](architecture/ssl.md) | Deployed | Tailscale certificate renewal for the TrueNAS web interface |
| [SSO setup](architecture/sso.md) | Deployed | Authelia forward-auth and OIDC for Jellyfin and Portainer |
| [lab-storage-mac-01](proposals/lab-storage-mac-01.md) | Planned | Planned cold storage host with SMB |
| [Household finance stack (RFC-001)](proposals/rfc-001-agent-first-self-hosted-household-finance-stack.md) | Planned | Agent-first self-hosted household finance proposal |
| [Architecture and standards](proposals/architecture-and-standards.md) | Superseded | Historical repository specification |

## Architecture documents

The [System architecture](architecture/README.md) document gives the overview.
The [Network](architecture/network.md) document is the network source of truth.
Update the deployed documents after each configuration change.

## Proposal documents

Do not deploy a planned host from a proposal alone.
Add a host document after the hardware installation.
Superseded documents do not describe the current state.
