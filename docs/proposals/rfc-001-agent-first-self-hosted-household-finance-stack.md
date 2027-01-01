# RFC-001: Agent-First Self-Hosted Household Finance Stack on `home-nas-server-01`

| Field | Value |
| :--- | :--- |
| **RFC ID** | `RFC-001` |
| **Title** | Agent-First Self-Hosted Household Finance Stack (Actual Budget + PocketBase + Telegram) |
| **Status** | Proposed (Core Stack Finalized via `FIN-01`) |
| **Date** | 2027-01-01 |
| **Target Host** | `home-nas-server-01` (TrueNAS SCALE, `TZ=Etc/GMT-7`) |
| **Stakeholders** | Household members |

---

## 1. Summary

This RFC captures the architecture and operational decisions agreed in this session for a self-hosted household finance system for two household members.
Rather than replacing the ledger with a custom app or forcing manual entry into a mobile UI, the system separates **core ledger reporting** (**Actual Budget**), **agent state & staging** (**PocketBase** on `/mnt/fast`), **asynchronous mobile ingress** (**Telegram Long Polling**), and **agent orchestration** (**Hermes Agent** + **9router**).

---

## 2. Context & Goals

### 2.1 Background
* Migrating historical transaction data from **MoneyLover** (CSV export).
* Household usage involves two household users across iOS and Android devices, accessed over Tailscale/LAN.
* Prior architecture decisions on `home-nas-server-01` favor KISS simplicity, blast-radius isolation, kebab-case naming, blackout/non-LED hardware discipline, and `TZ=Etc/GMT-7`.

### 2.2 Goals
* **Agent-first ingestion:** Accept voice notes, receipt photos, screenshots, and PDF statements asynchronously from mobile, then commit structured transactions via MCP/SDK/wrapper.
* **Dashboard/read parity:** Keep Actual Budget for charts, balances, and historical reporting over Tailscale HTTPS.
* **Weekly envelope pacing:** Proactively alert at Monday 08:00 (`TZ=Etc/GMT-7`) when weekly spend crosses a threshold (e.g., 10M VND/month groceries, 2M spent in W1 vs. 1.5M threshold -> 8M remaining across 3 weeks) and suggest redistribution without silently mutating Actual's monthly `budget_month`.
* **Multi-bucket forecasting:** Estimate future allocations across fixed bills, daily/monthly variable envelopes, sinking funds, savings, and multiple income streams using 3 scenarios (`conservative`, `base`, `stretch`) with human-in-the-loop confirmation.
* **Zero inbound router ports:** Avoid exposing home services directly to the public internet.

### 2.3 Non-Goals
* Building a custom mobile finance frontend from scratch.
* Converting an SSD/HDD partition into a local S3 service (e.g., MinIO/Garage) solely for PocketBase storage.
* Replacing ZFS/TrueNAS media storage with PocketBase file attachments.

---

## 3. Architecture Overview

```text
[Mobile: Household user]
   |  voice / photo / screenshot / PDF (async, no VPN required to send)
   v
[Telegram Bot Ingress]  (Long Polling, 0 inbound ports, allowlisted user_ids)
   |
   v
[Hermes Agent + 9router + Whisper]  (OCR/parse, confidence score, hashes)
   |
   +--> [PocketBase @ /mnt/fast/app/pocketbase/pb_data]
   |       |-- staging_transactions (raw_file, source_hash, content_hash, status)
   |       |-- envelope_configs (weekly_threshold, rollover_mode, bucket_type)
   |       |-- weekly_pacing_runs (idempotent Monday alerts)
   |       +-- forecast_runs (3-scenario plans, MAPE tracking)
   |
   +--> [Serialized Commit Worker / MCP / @actual-app/api]
           |
           v
        [Actual Budget @ /mnt/fast/app/actual-budget/data]  (Tailscale HTTPS UI)
```