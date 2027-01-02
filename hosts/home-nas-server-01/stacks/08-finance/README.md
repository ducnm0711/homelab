# Finance stack

This stack runs Actual Budget, PocketBase, and `actual-mcp`.
Issue FIN-01 (#44) tracks this stack.
All services use timezone `Etc/GMT-7`.
All services restart with the `unless-stopped` policy.
No service publishes a host port.
Actual Budget serves at `https://home-finance.akita-beaufort.ts.net`.
The `actual-mcp` service has no Traefik route.
Only containers on the `proxy` network can connect to `actual-mcp` on port `3000`.

## Install the stack

Create the data directories on the NAS host:

```bash
mkdir -p /mnt/fast/app/actual-budget /mnt/fast/app/pocketbase/pb_data /mnt/fast/app/actual-mcp
chown -R 568:568 /mnt/fast/app/actual-budget /mnt/fast/app/pocketbase /mnt/fast/app/actual-mcp
```

## Configure `actual-mcp`

The `actual-mcp` service uses the upstream image `sstefanov/actual-mcp`.
The image provides Model Context Protocol tools for Actual Budget.
The service connects to Actual Budget at `http://actual-budget:5006`.
The service uses a local data directory for the synced budget copy.
Do not share the Actual Budget data directory with `actual-mcp`.
The service runs with write tools enabled.
The Compose file sets the `--enable-write` flag by operator choice.
Remove the flag and redeploy the finance stack for read-only mode.

Create the `.env` file on the NAS host before deployment:

```bash
cp .env.example .env
chmod 600 .env
```

Set each value in the `.env` file:

- Set `ACTUAL_PASSWORD` to the Actual Budget server password.
- Set `ACTUAL_BUDGET_SYNC_ID` to the household budget sync ID.
- Set `BEARER_TOKEN` to a generated random value.

Generate the bearer token with this command:

```bash
openssl rand -hex 32
```

Copy the budget sync ID from the Actual Budget file settings.
If you do not set the sync ID, the server uses the first budget.
Do not commit the `.env` file to the repository.
If Portainer does not resolve the `.env` file, set the same values in the Portainer stack environment settings.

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

The `actual-mcp` service signs in to Actual Budget with the server password.
The service sends the password to `http://actual-budget:5006` only.
If issue #54 enforces OpenID login, replace the password with a session token.
The session token expires after the period that you set on the Actual Budget server.

PocketBase has no Traefik route.
Access the PocketBase admin UI from a container on the `proxy` network only.
Add a temporary route only for a supervised setup session.
Remove the temporary route after setup.
Create the PocketBase superuser on first login.

## Verify the stack

Verify the health status of all containers after deployment:

```bash
docker inspect --format '{{.State.Health.Status}}' actual-budget
docker inspect --format '{{.State.Health.Status}}' pocketbase
docker inspect --format '{{.State.Health.Status}}' actual-mcp
```

Each command must print `healthy`.

Verify the Actual Budget connection from the `actual-mcp` container:

```bash
docker exec actual-mcp node build/index.js --test-resources
```

The command must list each account in the selected budget.
If the command fails, check the logs for an authentication error:

```bash
docker logs actual-mcp
```

The server connects to Actual Budget on the first tool call.
An expired session token also causes an authentication error on the first tool call.

Connect an MCP client from a container on the `proxy` network only.
Use the URL `http://actual-mcp:3000/mcp`.
Send the bearer token in the `Authorization` header.
Use `Bearer` as the scheme name.
Do not publish a host port for this service.
