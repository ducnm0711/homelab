# Network (Underlay) — Deployed

This document describes the **deployed** underlay/network state for the homelab edge and LAN segmentation.  
**Source of truth (deployed):** this file.  
**Reference/script (read-only in repo):** [`network-config-draft.sh`](../../scripts/network-config-draft.sh) is an OpenWrt 25.12.6 (NR3053) configuration script kept as a reference; it is **not** updated by routine doc changes and may not reflect every live tweak. When in doubt, trust the live router/config and update this doc.

## Edge / Internet

- **ISP/ONT (Viettel):** default router mode left in place at **`192.168.1.1`** (untouched).
- **Router:** SDMC **NR3053**, running **OpenWrt 25.12.6**.
- **WAN (NR3053):** static **`192.168.1.2/24`**, gateway **`192.168.1.1`**, custom DNS **`1.1.1.1`** (script reference also lists `8.8.8.8` fallback in the finalized script). Connected to **Viettel modem/ONT LAN port 2**.
- **No inbound port forwarding** is relied on for homelab app exposure (app access is via Tailscale/Traefik as described in `architecture/README.md`).

## Switches / physical notes (as deployed)

- `home-nas-server-01` (TrueNAS SCALE) is wired via a **TP-Link LS108G** switch on NR3053 **lan1**.

## Bridge / VLAN segmentation (DSA)

- Bridge: `br-lan` with VLAN filtering (DSA). Three VLANs are used:

| VLAN | Name (intent) | Bridge device | Ports (untagged) | Wi‑Fi |
|------|----------------|---------------|------------------|-------|
| 10 | Infra | `br-lan.10` | `lan1`, `lan2` | — |
| 20 | Trusted | `br-lan.20` | `lan3` | `Lab-Trusted` (5 GHz, radio1) |
| 30 | IoT | `br-lan.30` | — | `Lab-IoT` (2.4 GHz, radio0) |

## Addressing (deployed)

Prefix length **`/24`** (255.255.255.0) for all homelab subnets.

### VLAN10 — Infra (`network.lan`, `br-lan.10`)

- **Gateway/Router:** `10.10.10.1/24` (Viettel/SDMC NR3053, `br-lan.10`)
- **DHCP:** start `100`, limit `100` → pool **`10.10.10.100–10.10.10.199`**, lease **12h**
- **DNS (DHCP option 6):** `10.10.10.11` (Pi-hole)

**Static/reserved hosts (deployed):**

| IP | Host | Notes |
|----|------|-------|
| `10.10.10.1` | Viettel/SDMC NR3053 Gateway | `br-lan.10` / infra |
| `10.10.10.11` | `dns-sinkhole-pi-01` | Raspberry Pi 3B, wired to NR3053 `lan2`. Pi-hole v6 + dnscrypt-proxy; `dns.listeningMode = ALL` |
| `10.10.10.69` | `home-nas-server-01` | TrueNAS SCALE + Docker stacks + Tailscale subnet router, wired via TP-Link LS108G on NR3053 `lan1` |

### VLAN20 — Trusted (`network.trusted`, `br-lan.20`)

- **Gateway/Router:** `10.10.20.1/24`
- **DHCP:** start `100`, limit `100` → pool **`10.10.20.100–10.10.20.199`**, lease **12h**
- **DNS (DHCP option 6):** `10.10.10.11`

### VLAN30 — IoT (`network.iot`, `br-lan.30`)

- **Gateway/Router:** `10.10.30.1/24`
- **DHCP:** start `100`, limit `100` → pool **`10.10.30.100–10.10.30.199`**, lease **12h**
- **DNS (DHCP option 6):** `10.10.10.11`
- **Router UI/input:** IoT zone input is **`REJECT`** (devices/clients on IoT should not manage the router).

## Wi‑Fi (deployed)

| SSID | Band | Bridge/network | Security | Notes |
|------|------|----------------|----------|-------|
| `Lab-Trusted` | 5 GHz (radio1) | `trusted` / VLAN 20 | WPA2/WPA3-SAE mixed (`sae-mixed`) | Country `VN` |
| `Lab-IoT` | 2.4 GHz (radio0) | `iot` / VLAN 30 | WPA2-PSK AES (`psk2+ccmp`) | Country `VN`; AP client isolation **`isolate='1'`** |

## Firewall (deployed intent)

Behavior implemented on NR3053 (OpenWrt firewall zones/rules), summarized:

- **Zones (conceptual):** `infra` (VLAN10 / `lan` network), `trusted` (VLAN20), `iot` (VLAN30). `iot` has **input `REJECT`** to the router.
- **Inter-VLAN / forwarding (high level):** `trusted` may reach `infra`, `iot`, and `wan` as allowed by rules; `iot` is restricted (see DNS rules and isolation). Exact forward set matches the deployed script/reference intent; prefer router config for the final word.
- **Rules (deployed):**
  - **Block-Lab-to-Family-LAN:** drop all Lab traffic destined to **`192.168.1.0/24`** via WAN (prevents homelab subnets from reaching the Viettel/LAN side range used by the ONT/default LAN).
  - **Allow-Trusted-DNS-to-PiHole** and **Allow-IoT-DNS-to-PiHole:** allow TCP/UDP **53** from Trusted/IoT to **`10.10.10.11`** on Infra.
  - **Block-IoT-External-DNS:** reject IoT TCP/UDP **53** and **853** to WAN (forces IoT DNS through the allowed path to Pi-hole policy).
- **Upstream DNS behavior on router/WAN:** router uses custom DNS **`1.1.1.1`** (with **`8.8.8.8`** noted as fallback in the finalized script reference).

## Related docs

- Application/ingress topology (Tailscale dual-tailnet, Traefik, Portainer): [`architecture/README.md`](architecture/README.md)
- Reference OpenWrt script (read-only): [`network-config-draft.sh`](../../scripts/network-config-draft.sh)