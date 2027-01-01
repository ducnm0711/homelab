# SSO setup

This document describes the single sign-on design for the applications on `home-nas-server-01`.
Authelia is the identity provider for all applications.
Traefik is the entry point for all tailnet application routes.
The application host name is `home-media.akita-beaufort.ts.net`.
The [TrueNAS deployment guide](https://github.com/ducnm0711/homelab/blob/main/hosts/home-nas-server-01/stacks/README.md) gives the stack deployment steps.
This document is the canonical reference for the SSO configuration.

## Design

Two mechanisms connect an application to Authelia.
Forward-auth uses the Traefik middleware `authelia@docker`.
OIDC uses a login in the application itself.
Forward-auth protects the route before the request reaches the application.
OIDC authenticates the user in the application login flow.

| Application | Route | Mechanism | Final gate | Application login |
| :--- | :--- | :--- | :--- | :--- |
| Homepage | `/` | Forward-auth | Authelia | None |
| Traefik dashboard | `/dashboard/` | Forward-auth | Authelia | None |
| Radarr | `/radarr` | Forward-auth | Authelia | External |
| Sonarr | `/sonarr` | Forward-auth | Authelia | External |
| Bazarr | `/bazarr` | Forward-auth | Authelia | None |
| qBittorrent | `/qbittorrent` | Forward-auth | Authelia | Native |
| Jellyfin | `/jellyfin` | OIDC plugin | SSO Authentication plugin | Authelia via SSO Authentication |
| Portainer | `/portainer/` | OIDC native | Portainer OAuth | Authelia via OAuth |
| Prowlarr | LAN only | None | Native LAN login | Native |

Prowlarr has no Traefik route.
Prowlarr keeps the native LAN login.
Byparr has no Traefik route and has no user login.

## Prerequisites

Deploy the stacks in this order:

1. `00-vpn-stack`.
2. `01-media-stack`.
3. `02-auth-stack`.

All stacks join the external Docker network `proxy`.
The VPN stack creates the `proxy` network.
The temporary `setup-auth@file` basic auth gate protects the routes during setup.
Do not switch a route to Authelia until the application works with basic auth.
Do not remove the `setup` user until Jellyfin and Portainer SSO both work.

## Authelia setup

The auth stack is in [`02-auth-stack`](https://github.com/ducnm0711/homelab/blob/main/hosts/home-nas-server-01/stacks/02-auth-stack/compose.yaml).
Authelia serves the portal at `/auth`.
Authelia listens on `tcp://:9091/auth` in the container.
Traefik forwards `/auth` requests to the Authelia service on the `proxy` network.
The forward-auth middleware sends requests to `http://authelia:9091/auth/api/authz/forward-auth`.

Create the config and secrets directories:

```bash
mkdir -p /mnt/fast/app/authelia/secrets
cp hosts/home-nas-server-01/stacks/02-auth-stack/configuration.yml /mnt/fast/app/authelia/configuration.yml
cp hosts/home-nas-server-01/stacks/02-auth-stack/users.yml /mnt/fast/app/authelia/users.yml
```

Generate the session secret, the storage key, and the OIDC HMAC secret:

```bash
openssl rand -hex 32 > /mnt/fast/app/authelia/secrets/session_secret
openssl rand -hex 32 > /mnt/fast/app/authelia/secrets/storage_key
openssl rand -hex 32 > /mnt/fast/app/authelia/secrets/oidc_hmac
```

The Compose file reads the OIDC HMAC secret from `secrets/oidc_hmac`.
The environment variable is `AUTHELIA_IDENTITY_PROVIDERS_OIDC_HMAC_SECRET_FILE`.

Set the owner and restrict the secret files:

```bash
chown -R 568:568 /mnt/fast/app/authelia
chmod 600 /mnt/fast/app/authelia/secrets/*
```

The `configuration.yml` file uses the `secret` template function.
The Authelia service must set `X_AUTHELIA_CONFIG_FILTERS: template`.

Generate a password hash for each user locally:

```bash
docker run --rm authelia/authelia:4.39 authelia crypto hash generate argon2 --password 'your-password'
```

Add the digest and the user details to `/mnt/fast/app/authelia/users.yml`.
Do not copy a password hash from the repository example file.
Do not commit secrets to git.

Set the user groups in `users.yml`:

```yaml
groups: [admins, jellyfin-users]
```

The `jellyfin-users` group is the normal Jellyfin login role.
The `admins` group is the Jellyfin admin role.

Deploy `02-auth-stack` as a Portainer stack.
Open `/auth` and confirm that the Authelia portal works.

### Access control and sessions

The access control default policy is `deny`.
The bypass rule covers `/auth` and `/jellyfin` paths.
All other paths on the host require one-factor authentication.
A session lasts 12 hours.
A session expires after 2 hours of inactivity.

For each protected request, Authelia sends these headers to the application:

- `Remote-User`
- `Remote-Groups`
- `Remote-Email`
- `Remote-Name`

## Forward-auth rollout

An application joins SSO when its Traefik router uses `authelia@docker`.
The forward-auth middleware redirects an unauthenticated request to `/auth`.
After login, Authelia sends the user headers to the application.

Switch one route at a time.
Use this order:

1. Homepage.
2. Traefik dashboard.
3. Radarr.
4. Sonarr.
5. Bazarr.
6. qBittorrent.

For each route, complete these steps:

1. Confirm that the route works with basic auth.
2. Change the middleware to `authelia@docker`.
3. Confirm that the route redirects to `/auth`.
4. Sign in with the Authelia user.
5. Confirm that the application loads.

Do not change Jellyfin or Portainer in this step.
Keep the `setup-auth@file` middleware on both.
Complete the Jellyfin and Portainer sections below before you remove a setup gate.

### Radarr and Sonarr

Radarr and Sonarr use `External` authentication after the Authelia gate works.
This mode disables the application login.
The Authelia gate does the login check.

1. Verify that Authelia blocks the route:

   ```bash
   curl -s -o /dev/null -w '%{http_code}\n' https://home-media.akita-beaufort.ts.net/radarr
   ```

   The command returns `302` or `401`.
2. Stop the container.
3. Open `/mnt/fast/app/<app>/config.xml`.
4. Set `AuthenticationMethod` to `External`.
5. Set `AuthenticationRequired` to `Enabled`.
6. Start the container.

Do not set `External` until the Authelia gate works.
Without the gate, the application login is open.

### Bazarr

Bazarr does not need its own login because Authelia protects the route.

1. Open `Settings > General > Authentication`.
2. Set `Authentication` to `None`.

### qBittorrent

The qBittorrent router uses `authelia@docker` in the final state.
qBittorrent keeps its native login behind the Authelia gate.
Do not set `External` authentication for qBittorrent.
The Compose file also publishes LAN host port `8080` for qBittorrent.

### API clients

Authelia protects the full application route.
An internal application reaches another application by container name.
This traffic does not pass through Traefik.
An external API client that uses the Tailscale route is blocked by Authelia.
If a client cannot use a session cookie, add a separate router for the API path.
Use a higher priority for the API router.
Do not add the `authelia@docker` middleware to the API router.

## SSO for Jellyfin

Jellyfin is the exception in this design.
Jellyfin does not use the `authelia@docker` middleware.
The SSO Authentication plugin handles the Jellyfin login.
The Authelia bypass rule `^/jellyfin(/.*)?$` lets the plugin start the Authelia login flow.

### Plugin record

The installed plugin shows this record in the Jellyfin plugin list:

| Field | Value |
| :--- | :--- |
| Plugin | SSO Authentication |
| Status | Active |
| Version | `5.1.1.0` |
| Developer | `k0lin` |

The K0lin plugin catalog lists version `5.1.1`.
The installed plugin page shows version `5.1.1.0`.
The two forms describe the same plugin release.
Plugin version 5.1 and later requires Jellyfin 12.0 or later.
The media stack runs Jellyfin `12.4`.
Keep the `setup` basic auth gate until the SSO login works.

### Prepare the Authelia OIDC client

The Authelia OIDC client is in `02-auth-stack/configuration.yml`.
The client ID is `jellyfin`.
The redirect URI is `https://home-media.akita-beaufort.ts.net/jellyfin/sso/OID/redirect/authelia`.
The client requests the `openid`, `profile`, `email`, and `groups` scopes.
The client uses `client_secret_post` for token endpoint authentication.
The client does not require PKCE.

Generate the OIDC signing key and the client secret:

```bash
openssl genpkey -algorithm RSA -out /mnt/fast/app/authelia/secrets/oidc.pem -pkeyopt rsa_keygen_bits:4096
openssl rand -hex 32 > /mnt/fast/app/authelia/secrets/jellyfin_client_secret
chown 568:568 /mnt/fast/app/authelia/secrets/oidc.pem /mnt/fast/app/authelia/secrets/jellyfin_client_secret
chmod 600 /mnt/fast/app/authelia/secrets/oidc.pem /mnt/fast/app/authelia/secrets/jellyfin_client_secret
```

Do not use a short or simple client secret.

Deploy or restart `02-auth-stack`.
Confirm that Authelia starts without errors:

```bash
docker logs authelia
```

Confirm that Authelia serves the discovery document:

```bash
curl -fsS https://home-media.akita-beaufort.ts.net/auth/.well-known/openid-configuration
```

### Install the SSO Authentication plugin

1. Open the Jellyfin dashboard.
2. Open `Plugins > Repositories`.
3. Add the K0lin manifest URL:

   ```text
   https://raw.githubusercontent.com/k0lin/jellyfin-plugin-sso/manifest-release/manifest.json
   ```

4. Open `Plugins > Catalog`.
5. Install `SSO Authentication` version `5.1.1`.
6. Restart Jellyfin.
7. Confirm that `/mnt/fast/app/jellyfin/plugins/SSO-Auth` is owned by UID/GID `568`.
8. Confirm that the plugin list shows status Active, version `5.1.1.0`, and developer `k0lin`.

Do not use the 9p4 manifest with Jellyfin 12.4.
The 9p4 manifest serves an older plugin for Jellyfin 10.11.

### Configure the Authelia provider

1. Open `Dashboard > Plugins`.
2. Select the `SSO Authentication` settings page.
3. Add a provider with these values:

   | Field | Value |
   | :--- | :--- |
   | Name of OpenID Provider | `authelia` |
   | OpenID Endpoint | `https://home-media.akita-beaufort.ts.net/auth` |
   | OpenID Client ID | `jellyfin` |
   | OpenID client secret | The contents of `jellyfin_client_secret` |
   | Enabled | Checked |
   | Enable Authorization by Plugin | Checked |
   | Enable All Folders | Checked |
   | Roles | `jellyfin-users` |
   | Admin Roles | `admins` |
   | Preserve Existing Admin Permissions | Checked |
   | Role Claim | `groups` |
   | OIDC Scopes | `groups` |
   | Disable Pushed Authorization (Insecure) | Checked if Authelia logs a method mismatch |
   | Scheme Override | `https` |

   The provider name `authelia` must match the last part of the Authelia redirect URI.
   Leave `Enable Authorization by Plugin` unchecked at first if an existing administrator account is not protected.
   A plugin login can overwrite the permissions of an account with the same name.
   Enable `Preserve Existing Admin Permissions` before you enable plugin authorization.
   Enable `Disable Pushed Authorization (Insecure)` if Authelia logs a method mismatch between the push request and the token request.

4. Save the settings.
5. Restart Jellyfin.

### Add the login button

1. Open `Dashboard > General`.
2. Open `Branding`.
3. Put this text in the `Login disclaimer` field:

   ```html
   <a href="/jellyfin/sso/OID/start/authelia">Sign in with Authelia</a>
   ```

4. Save the settings.

The provider name in the URL must match `authelia`.

### Jellyfin customization notes

The Jellyfin Compose service sets the base URL to `/jellyfin`.
The service sets the `extra_hosts` entry for `home-media.akita-beaufort.ts.net`.
The entry maps the host name to the Traefik address `172.16.2.2`.
The plugin uses this entry to reach the Authelia discovery document.
Check this entry first if the plugin cannot reach Authelia.

### Test the login

1. Open a private browser window.
2. Open `https://home-media.akita-beaufort.ts.net/jellyfin`.
3. Click `Sign in with Authelia`.
4. Sign in with the Authelia user.
5. Click `Accept`.
6. Confirm that Jellyfin opens with your user.
7. Confirm that the local Jellyfin administrator login still works.
8. Link an existing Jellyfin user at `/jellyfin/SSOViews/linking` if the plugin creates a second account.

### Remove the setup gate

Remove `setup-auth@file` from the Jellyfin router if the router has the middleware.
Do not add `authelia@docker` to the Jellyfin router.
Keep the `^/jellyfin(/.*)?$` bypass rule in the Authelia access control list.
Keep the local Jellyfin administrator account for recovery.
Set `log.level` back to `info` if you changed the log level.
Remove the `setup` user only after Jellyfin and Portainer both use SSO.

## SSO for Portainer

Portainer uses OAuth with a custom provider.
Portainer connects to Authelia as an OIDC client.
Portainer does not use the `authelia@docker` forward-auth middleware as the final gate.

The field values in this section come from the official Portainer OAuth documentation and the official Authelia Portainer integration guide.
The Authelia guide lists tested versions Authelia `4.38.0` and Portainer `2.21.4`.
The homelab runs Authelia `4.39` and Portainer CE `2.45.5`.
The current Portainer documentation confirms the same custom provider fields.

### Prepare the Authelia OIDC client

The Authelia OIDC client is in `02-auth-stack/configuration.yml`.
The client ID is `portainer`.
The redirect URIs cover the Portainer base URL with and without a trailing slash:

- `https://home-media.akita-beaufort.ts.net/portainer/`
- `https://home-media.akita-beaufort.ts.net/portainer`

The client requests the `openid`, `profile`, `email`, and `groups` scopes.
The client uses `client_secret_post` for token endpoint authentication.
The client does not require PKCE.

Generate the Portainer client secret:

```bash
openssl rand -hex 32 > /mnt/fast/app/authelia/secrets/portainer_client_secret
chown 568:568 /mnt/fast/app/authelia/secrets/portainer_client_secret
chmod 600 /mnt/fast/app/authelia/secrets/portainer_client_secret
```

Do not use a short or simple client secret.

Deploy or restart `02-auth-stack`.
Confirm that Authelia starts without errors:

```bash
docker logs authelia
```

Confirm that Authelia serves the discovery document:

```bash
curl -fsS https://home-media.akita-beaufort.ts.net/auth/.well-known/openid-configuration
```

### Portainer route customization

The Portainer Compose command sets `--base-url=/portainer`.
Traefik strips the `/portainer` prefix before it forwards the request.
The `portainer-strip` middleware performs the strip.
The Redirect URL in the OAuth settings must use the full base URL with the prefix.
Keep the `setup-auth@file` middleware on the Portainer router until the OAuth test passes.
Place `setup-auth@file` before `portainer-strip` in the middleware list.

### Configure the OAuth provider

1. Open Portainer as the local administrator.
2. Select `Settings`.
3. Select `Authentication`.
4. Set the authentication method to `OAuth`.
5. Set the provider to `Custom`.
6. Enter these values:

   | Field | Value |
   | :--- | :--- |
   | Client ID | `portainer` |
   | Client secret | The contents of `portainer_client_secret` |
   | Authorization URL | `https://home-media.akita-beaufort.ts.net/auth/api/oidc/authorization` |
   | Access token URL | `https://home-media.akita-beaufort.ts.net/auth/api/oidc/token` |
   | Resource URL | `https://home-media.akita-beaufort.ts.net/auth/api/oidc/userinfo` |
   | Redirect URL | `https://home-media.akita-beaufort.ts.net/portainer/` |
   | User identifier | `preferred_username` |
   | Scopes | `openid profile groups email` |
   | Auth style | In Params |

   The Auth style `In Params` matches the `client_secret_post` token method in the Authelia client.
   The Authelia root path is `/auth` in this homelab.
   The OIDC endpoint paths follow the `/auth` root path.

7. Enable `Use SSO`.
   This option stops the provider from asking for credentials again in an active Authelia session.
8. Enable `Automatic user provisioning`.
   Portainer creates a local account for each OAuth user at the first login.
9. Leave `Hide internal authentication prompt` unchecked until the OAuth test passes.
   The internal administrator account stays available as the recovery path.
10. Click `Save settings`.

### Optional team and admin mapping

Portainer can assign users to teams from a claim.
Set the claim name to `groups` for automatic team membership.
Map the `admins` group to the administrator role if you use the admin assignment option.
Create a Portainer team for each other group value before you enable team mapping.
Set a default team only if ungrouped OAuth users must enter Portainer.

Note: The `groups` claim comes from the Authelia `groups` scope.
The claim is present only if the client requests the scope.
The Authelia client in this repository requests the scope.

### Test the login

1. Open a private browser window.
2. Open `https://home-media.akita-beaufort.ts.net/portainer/`.
3. Enter the setup basic auth credentials if the browser shows a basic auth prompt.
4. Sign in with the Authelia user.
5. Click `Accept` if Authelia shows a consent screen.
6. Confirm that Portainer opens with your user.
7. Confirm that the local Portainer administrator login still works.

### Remove the setup gate

Remove `setup-auth@file` from the Portainer router after the test passes.
Keep the `portainer-strip` middleware on the router.
Remove the `setup` user only after Jellyfin and Portainer both use SSO.
Keep the local Portainer administrator account for recovery.

### Break-glass access

Use the break-glass procedure in the deployment guide if the Tailscale route or Traefik is not available.
The procedure publishes host port `9000` for a repair window only.
Remove the port mapping after the repair.

## Cutover checklist

Complete these checks after each SSO change:

1. Confirm that the discovery document loads:

   ```bash
   curl -fsS https://home-media.akita-beaufort.ts.net/auth/.well-known/openid-configuration
   ```

2. Confirm that a protected route returns `302` or `401` without a session:

   ```bash
   curl -s -o /dev/null -w '%{http_code}\n' https://home-media.akita-beaufort.ts.net/radarr
   ```

3. Sign in to each switched application in a private browser window.
4. Confirm that the local administrator login still works in Jellyfin and Portainer.
5. Confirm that `log.level` is `info` in the Authelia configuration.

Remove the `setup` user only after Jellyfin and Portainer SSO both pass the test.

## Troubleshooting

- `invalid_client`: The client secret in the application does not match the Authelia secret file.
- `redirect_uri` error: The redirect URI does not match the Authelia client configuration.
- Pushed authorization error: Enable `Disable Pushed Authorization (Insecure)` in the Jellyfin plugin.
- Method mismatch: Authelia reports a method mismatch between the push request and the token request.
  Enable `Disable Pushed Authorization (Insecure)` and save.
- Discovery error: Enable `Do Not Validate OpenID Endpoints (Insecure)` in the Jellyfin plugin.
- Jellyfin cannot reach Authelia: Check the DNS alias and the `extra_hosts` entry.
- Login loop in Jellyfin: Check the `/jellyfin` bypass rule.
  Remove any `authelia@docker` middleware from the Jellyfin router.
- Login loop in Portainer: Confirm the Redirect URL and the two Authelia redirect URIs.
  Confirm the `--base-url=/portainer` command and the `portainer-strip` middleware.
- OAuth token error in Portainer: Confirm the Auth style is `In Params`.
  Confirm the client secret matches `portainer_client_secret`.

## Related documents

- [System architecture](index.md)
- [Media stack](media-stack.md)
- [TrueNAS deployment guide](https://github.com/ducnm0711/homelab/blob/main/hosts/home-nas-server-01/stacks/README.md)
- [Document index](../index.md)
