# Finance stack

This stack runs Actual Budget and PocketBase.
Issue FIN-01 (#44) tracks this stack.
Both services use timezone `Etc/GMT-7`.
Both services restart with the `unless-stopped` policy.
Neither service publishes a host port.
Actual Budget serves at `https://home-finance.akita-beaufort.ts.net`.

## Install the stack

Create the data directories on the NAS host:

```bash
mkdir -p /mnt/fast/app/actual-budget /mnt/fast/app/pocketbase/pb_data
chown -R 568:568 /mnt/fast/app/actual-budget /mnt/fast/app/pocketbase
```

Deploy `08-finance` as a Portainer stack.

## Configure the home-finance service host name

The Tailscale node name is `home-media`.
The certificate resolver cannot issue certificates for CNAME names or alias names.
It issues certificates only for the node MagicDNS name.
It issues certificates only for approved Tailscale services.

Do the steps in this order:

1. Create the `home-finance` service in the Tailscale admin console.
2. Add the service port `tcp:443` to the service definition.
3. Add the tag owner rule to the tailnet policy.
4. Tag the `home-media` device in the Machines page.
5. Advertise the service from the Tailscale sidecar container.
6. Approve the pending advertisement in the admin console.
7. Grant tailnet clients access to the service on port `443`.
8. Restart the Traefik container.
9. Verify that the certificate error does not return.

### Add the tag owner rule

Add the tag owner rule to the existing `tagOwners` object:

```json
"tagOwners": {
  "tag:homelab": ["autogroup:admin"],
},
```

Add the tag `tag:homelab` to the `home-media` device.
Do the tag step before the advertise step.

### Advertise the service

Run the serve command from the NAS host:

```bash
docker exec 01-tailscale tailscale serve --service=svc:home-finance --bg --tcp=443 tcp://127.0.0.1:443
```

The command stops with this error if the device has no tag:

```text
service hosts must be tagged nodes
```

The command must print this output:

```text
This machine is configured as a service proxy for svc:home-finance, but approval from an admin is required. Once approved, it will be available in your Tailnet as:

|-- tcp://home-finance.akita-beaufort.ts.net:443
|--> tcp://127.0.0.1:443

Serve started and running in the background.
```

### Approve the service

Open the `home-finance` service page in the admin console.
Select Approve in the Service hosts section.
Approve the pending `home-media` advertisement.

### Grant access to clients

Add a grant for the destination `svc:home-finance`.
Set the grant port to `443`.
A wildcard destination does not cover a service destination.

### Restart and verify

Restart the Traefik container and check the service status:

```bash
docker restart 00-traefik
docker exec 01-tailscale tailscale serve status
```

Traefik must stop logging `Unable to fetch certificate for domain "home-finance.akita-beaufort.ts.net"`.
The serve configuration persists in the Tailscale state volume.
You do not need to run the serve command after a container restart.
To disable the service proxy, run `tailscale serve --service=svc:home-finance --tcp=443 off` in the sidecar container.
To remove the service configuration, run `tailscale serve clear svc:home-finance` in the sidecar container.

## Sign in to the applications

Actual Budget keeps its native login for first setup.
Set a strong server password on the first login.
Do not add the `authelia@docker` middleware to the Actual Budget router.
A forward-auth login page breaks the mobile apps and API sync.
Single sign-on for Actual Budget uses OpenID Connect.
Issue #54 tracks the Authelia OIDC client and multi-user setup.
Issue #54 is a sub-issue of FIN-01 (#44).

PocketBase has no Traefik route.
Access the PocketBase admin UI from a container on the `proxy` network only.
Add a temporary route only for a supervised setup session.
Remove the temporary route after setup.
Create the PocketBase superuser on first login.

## Verify the stack

Verify the health status of both containers after deployment:

```bash
docker inspect --format '{{.State.Health.Status}}' actual-budget
docker inspect --format '{{.State.Health.Status}}' pocketbase
```

Each command must print `healthy`.
