# Network underlay - deployed state

This document describes the deployed underlay network.
The underlay covers the edge, the VLANs, the addressing, and the firewall.
This file is the source of truth for the deployed state.
The file [`network-config-draft.sh`](https://github.com/ducnm0711/homelab/blob/main/scripts/network-config-draft.sh) is a read-only reference.
The script configures OpenWrt 25.12.6 on an SDMC NR3053 router.
The script may lag live changes.
Trust the live router configuration when records disagree.
Update this document after each network change.

## Edge and Internet

- The Viettel ONT uses router mode at `192.168.1.1`.
- The ONT stays untouched.
- The router is an SDMC NR3053.
- The router runs OpenWrt 25.12.6.
- The NR3053 WAN side uses the static address `192.168.1.2/24`.
- The WAN gateway is `192.168.1.1`.
- The WAN DNS server is `1.1.1.1`.
- The reference script also lists `8.8.8.8` as a fallback DNS server.
- The NR3053 connects to LAN port 2 on the Viettel ONT.
- No inbound port forwarding exposes homelab applications.
- Tailscale and Traefik provide application access.
- See [System architecture](index.md) for the application topology.

## Topology

The diagram shows the deployed topology.

```text
Viettel ONT (192.168.1.1)
├── LAN 1 & WLAN ──► Family Network (192.168.1.0/24 - untouched, blocked from Lab)
└── LAN 2 ─────────► NR3053 OpenWrt 25.12.6 (WAN: 192.168.1.2)
                    ├── LAN 1 ───────► VLAN 10: Infra (10.10.10.0/24) ──► TrueNAS (.69)
                    ├── LAN 2 ───────► VLAN 10: Infra (10.10.10.0/24) ──► Pi-hole DNS (.11)
                    ├── LAN 3 + 5GHz ► VLAN 20: Trusted (10.10.20.0/24) ► Desktop, MacBook & Phone (SSID: Lab-Trusted)
                    └── Wi-Fi 2.4GHz ► VLAN 30: IoT (10.10.30.0/24) ────► Sensors & Purifier (SSID: Lab-IoT, Isolated)
```

## VLAN segmentation

The router uses bridge `br-lan` with VLAN filtering.
The router uses DSA for the bridge ports.
Three VLANs are in use.

| VLAN | Name | Bridge device | Untagged ports | Wi-Fi |
| --- | --- | --- | --- | --- |
| 10 | Infra | `br-lan.10` | `lan1`, `lan2` | None |
| 20 | Trusted | `br-lan.20` | `lan3` | `Lab-Trusted` on 5 GHz, radio1 |
| 30 | IoT | `br-lan.30` | None | `Lab-IoT` on 2.4 GHz, radio0 |

## Addressing

All homelab subnets use the prefix length `/24`.
The mask is `255.255.255.0`.

### VLAN 10 - Infra

The VLAN uses network `network.lan` and device `br-lan.10`.
The gateway is `10.10.10.1/24` on the NR3053.

- DHCP starts at `100` and uses a limit of `100`.
- The DHCP pool is `10.10.10.100-10.10.10.199`.
- The lease time is 12 hours.
- DHCP option 6 gives DNS server `10.10.10.11`.

| IP address | Host | Notes |
| --- | --- | --- |
| `10.10.10.1` | NR3053 gateway | Infra network on `br-lan.10` |
| `10.10.10.11` | `dns-sinkhole-pi-01` | Pi-hole v6 and dnscrypt-proxy on NR3053 `lan2` |
| `10.10.10.69` | `home-nas-server-01` | TrueNAS SCALE, Docker stacks, and Tailscale subnet router |

The Pi-hole setting `dns.listeningMode` is `ALL`.

### VLAN 20 - Trusted

The VLAN uses network `network.trusted` and device `br-lan.20`.
The gateway is `10.10.20.1/24`.

- DHCP starts at `100` and uses a limit of `100`.
- The DHCP pool is `10.10.20.100-10.10.20.199`.
- The lease time is 12 hours.
- DHCP gives DNS server `10.10.10.11`.

### VLAN 30 - IoT

The VLAN uses network `network.iot` and device `br-lan.30`.
The gateway is `10.10.30.1/24`.

- DHCP starts at `100` and uses a limit of `100`.
- The DHCP pool is `10.10.30.100-10.10.30.199`.
- The lease time is 12 hours.
- DHCP gives DNS server `10.10.10.11`.
- The IoT zone rejects input to the router.

## Wi-Fi

| SSID | Band | Network | Security |
| --- | --- | --- | --- |
| `Lab-Trusted` | 5 GHz, radio1 | `trusted`, VLAN 20 | WPA2 and WPA3 SAE mixed mode |
| `Lab-IoT` | 2.4 GHz, radio0 | `iot`, VLAN 30 | WPA2-PSK with AES |

The router security setting for `Lab-Trusted` is `sae-mixed`.
The router security setting for `Lab-IoT` is `psk2+ccmp`.
Both wireless networks use country code `VN`.
The IoT network isolates wireless clients from each other.

## Firewall

The NR3053 firewall uses the zones `infra`, `trusted`, and `iot`.
VLAN 10 uses the `infra` zone.
VLAN 20 uses the `trusted` zone.
VLAN 30 uses the `iot` zone.
Trusted traffic may reach the infra, IoT, and WAN zones when a rule allows the traffic.
The live router configuration is the final reference for the exact forwarding rules.

- Rule `Block-Lab-to-Family-LAN` drops lab traffic to `192.168.1.0/24` through the WAN side.
- Rule `Allow-Trusted-DNS-to-PiHole` allows TCP and UDP port 53 from Trusted to `10.10.10.11`.
- Rule `Allow-IoT-DNS-to-PiHole` allows TCP and UDP port 53 from IoT to `10.10.10.11`.
- Rule `Block-IoT-External-DNS` rejects IoT TCP and UDP ports 53 and 853 to the WAN side.
- The router WAN side uses DNS server `1.1.1.1`.
- The reference script also lists `8.8.8.8` as a fallback DNS server.

## Related documents

- [System architecture](index.md)
- [Storage pools](storage.md)
- [`network-config-draft.sh`](https://github.com/ducnm0711/homelab/blob/main/scripts/network-config-draft.sh)
