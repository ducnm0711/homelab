# Management SSL

The TrueNAS web UI uses a Tailscale TLS certificate.
The `renew-tailscale-cert.sh` script renews the certificate and binds it to the UI.

## Script

The script is in [`scripts/renew-tailscale-cert.sh`](https://github.com/ducnm0711/homelab/blob/main/scripts/renew-tailscale-cert.sh).

## Run

```bash
sudo ./renew-tailscale-cert.sh --dry-run
sudo ./renew-tailscale-cert.sh
```

## Behavior

1. The script checks the active UI certificate.
2. It renews the certificate when the expiry is within 15 days.
3. It imports the certificate into TrueNAS.
4. It binds the certificate to the UI.
5. It verifies the certificate served by the UI.
6. It deletes the previous managed certificate.

## Application certificates

Traefik uses the Tailscale certificate resolver for application routes.
The resolver issues a certificate for the sidecar node MagicDNS name.
The application host name is `home-media.akita-beaufort.ts.net`.
The resolver also issues certificates for approved Tailscale services on that node.
The service host name is `home-finance.akita-beaufort.ts.net`.

The resolver cannot issue a certificate for a CNAME name.
Traefik logs `Unable to fetch certificate` with the error `unexpected output: no delimiter`.
A service host must carry a tag before it can advertise a service.
The sidecar device carries the tag `tag:homelab`.
Traefik renews each managed certificate before the certificate expires.
See the finance stack section in the [TrueNAS deployment guide](https://github.com/ducnm0711/homelab/blob/main/hosts/home-nas-server-01/stacks/README.md) for the service setup steps.
