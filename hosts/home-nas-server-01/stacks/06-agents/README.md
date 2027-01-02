# Agents stack

This stack runs `9router`, `speaches`, and `hermes`.
The `9router` service routes model requests to upstream providers.
The `speaches` service transcribes audio on the CPU.
The `hermes` service runs the Telegram agent gateway.
All services use timezone `Etc/GMT-7`.
All services restart with the `unless-stopped` policy.
No service publishes a host port after setup.
No service has a Traefik route.
Only containers on the `proxy` network can connect to these services.
Deploy the `08-finance` stack before you deploy this stack.
The `hermes` service connects to `actual-mcp` in the finance stack.
The finance stack does not depend on this stack.

## Install the stack

Create the data directories on the NAS host:

```bash
mkdir -p /mnt/fast/app/9router/data /mnt/fast/app/speaches/hf-cache /mnt/fast/app/hermes/data
chown -R 568:568 /mnt/fast/app/9router /mnt/fast/app/speaches /mnt/fast/app/hermes
```

Create the `.env` file on the NAS host before deployment:

```bash
cp .env.example .env
chmod 600 .env
```

Generate the 9router JWT secret with this command:

```bash
openssl rand -hex 32
```

Set each value in the `.env` file:

- Set `JWT_SECRET` to the generated random value.
- Set `INITIAL_PASSWORD` to a strong dashboard password.
- Set `TELEGRAM_BOT_TOKEN` to the token from BotFather.
- Set `ALLOWED_USER_IDS` to the comma-separated Telegram user IDs.
- Set `ACTUAL_MCP_BEARER_TOKEN` to the finance stack bearer token.
- Leave `ROUTER_API_KEY` empty in phase 1.
- Do not commit the `.env` file to the repository.
- If Portainer does not resolve the `.env` file, set the same values in the Portainer stack environment settings.

Copy the Hermes configuration seed to the NAS host:

```bash
mkdir -p /mnt/fast/app/hermes/data
cp hermes/config.yaml.example /mnt/fast/app/hermes/data/config.yaml
chown 568:568 /mnt/fast/app/hermes/data/config.yaml
```

The live configuration file stays in the Hermes data directory.
Hermes migrates and rewrites the live file.
Do not mount the example file into the container.

## Phase 1: Set up 9router and Speaches

Comment out the `hermes` service in the deployed Compose file.
Add a temporary host bind to the `9router` service:

```yaml
    ports:
      - "127.0.0.1:20128:20128"
```

Deploy `06-agents` as a Portainer stack.
Open an SSH tunnel from your workstation to the NAS host:

```bash
ssh -L 20128:127.0.0.1:20128 <nas-host>
```

Open `http://localhost:20128` in your browser.
Sign in with the `INITIAL_PASSWORD` value.
Change the dashboard password after the first sign-in.
Connect one upstream provider in the dashboard.
Create a router API key in the dashboard.
Copy the router API key to a safe place.
Remove the temporary `ports` section from the `9router` service.
Redeploy the stack after you remove the bind.
The dashboard stays off the network edge after setup.

## Phase 2: Configure Hermes and deploy

Set `ROUTER_API_KEY` in the `.env` file.
Set the model default in `/mnt/fast/app/hermes/data/config.yaml`.
Use a model ID from the 9router dashboard.
Preload the Whisper model into the Speaches cache:

```bash
docker exec speaches curl -fsS -X POST "http://127.0.0.1:8000/v1/models/Systran/faster-whisper-medium"
```

The download needs about 2 GB of free space.
Restore the `hermes` service in the deployed Compose file.
Deploy `06-agents` as a Portainer stack.

## Sign in to the applications

The 9router dashboard has no permanent route.
Use the temporary tunnel procedure for later dashboard changes.
Add the temporary bind only for a supervised setup session.
Remove the temporary bind after each setup session.

The `hermes` service uses Telegram long polling.
Only users in `ALLOWED_USER_IDS` can command the bot.
The service connects to Actual Budget through `actual-mcp` only.
The `actual-mcp` service runs with write tools enabled.
The bot can change transactions in the finance stack.
Ask the bot to restate transaction details before each write.
Hermes stores state in `/opt/data` in the container.
The host directory is `/mnt/fast/app/hermes/data`.

## Verify the stack

Verify the health status of the 9router and Speaches containers:

```bash
docker inspect --format '{{.State.Health.Status}}' 9router
docker inspect --format '{{.State.Health.Status}}' speaches
```

Each command must print `healthy`.

Verify cross-service reachability from the Hermes container:

```bash
docker exec hermes wget -qO- http://9router:20128/api/health
docker exec hermes wget -qO- http://actual-mcp:3000/health
docker exec hermes curl -fsS http://speaches:8000/v1/models
```

Send a text message to the bot from an allowed user.
Send a voice message to the bot from an allowed user.
Each message must get a reply from the agent.
Check the Hermes logs if a message gets no reply:

```bash
docker logs hermes
```

If Speaches fails with a permission error, check the UID comment in the Compose file.
Remove the `user` line from the `speaches` service.
Change the owner of `/mnt/fast/app/speaches/hf-cache` to UID 1000.
Redeploy the stack after the change.

## Remove the stack

Remove the `06-agents` stack in Portainer.
Delete the `.env` file on the NAS host.
Delete the three app directories if you do not need the data.
The Hermes data directory contains the agent memory and configuration.
