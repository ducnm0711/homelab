cat << 'EOF' > /tmp/setup-nr3053.sh
#!/bin/sh
set -e

# === EDIT WIFI PASSWORDS HERE ===
PASS_TRUSTED="changeme"
PASS_IOT="changeme"

# 1. Detect actual DSA port names (handles lan1..lan3 vs lan1..lan4)
PORTS=$(uci get network.@device[0].ports)
echo "Detected br-lan ports: $PORTS"

# 2. Configure Static WAN (for Viettel Modem LAN 2 -> 192.168.1.2)
uci set network.wan.proto='static'
uci set network.wan.ipaddr='192.168.1.2'
uci set network.wan.netmask='255.255.255.0'
uci set network.wan.gateway='192.168.1.1'
uci set network.wan.peerdns='0'
uci -q delete network.wan.dns || true
uci add_list network.wan.dns='1.1.1.1'

# 3. Enable DSA Bridge VLAN Filtering explicitly (fixes OpenWrt 25.12 LuCI bug)
uci set network.@device[0].vlan_filtering='1'
while uci -q delete network.@bridge-vlan[0]; do :; done

# VLAN 10 (Infra): lan1 & lan2 Untagged
uci add network bridge-vlan
uci set network.@bridge-vlan[-1].device='br-lan'
uci set network.@bridge-vlan[-1].vlan='10'
uci set network.@bridge-vlan[-1].local='1'
uci add_list network.@bridge-vlan[-1].ports='lan1:u*'
uci add_list network.@bridge-vlan[-1].ports='lan2:u*'

# VLAN 20 (Trusted): lan3 Untagged
uci add network bridge-vlan
uci set network.@bridge-vlan[-1].device='br-lan'
uci set network.@bridge-vlan[-1].vlan='20'
uci set network.@bridge-vlan[-1].local='1'
uci add_list network.@bridge-vlan[-1].ports='lan3:u*'

# VLAN 30 (IoT): Wi-Fi only (no wired ports)
uci add network bridge-vlan
uci set network.@bridge-vlan[-1].device='br-lan'
uci set network.@bridge-vlan[-1].vlan='30'
uci set network.@bridge-vlan[-1].local='1'

# 4. Configure Subnets: lan (VLAN 10), trusted (VLAN 20), iot (VLAN 30)
uci set network.lan.device='br-lan.10'
uci set network.lan.proto='static'
uci set network.lan.ipaddr='10.10.10.1'
uci set network.lan.netmask='255.255.255.0'
uci -q delete network.lan.gateway || true

uci -q delete network.trusted || true
uci set network.trusted=interface
uci set network.trusted.proto='static'
uci set network.trusted.device='br-lan.20'
uci set network.trusted.ipaddr='10.10.20.1'
uci set network.trusted.netmask='255.255.255.0'

uci -q delete network.iot || true
uci set network.iot=interface
uci set network.iot.proto='static'
uci set network.iot.device='br-lan.30'
uci set network.iot.ipaddr='10.10.30.1'
uci set network.iot.netmask='255.255.255.0'

# 5. Configure DHCP + Option 6 (Pi-hole 10.10.10.11) on all 3 VLANs
uci -q delete dhcp.lan.dhcp_option || true
uci add_list dhcp.lan.dhcp_option='6,10.10.10.11'

uci -q delete dhcp.trusted || true
uci set dhcp.trusted=dhcp
uci set dhcp.trusted.interface='trusted'
uci set dhcp.trusted.start='100'
uci set dhcp.trusted.limit='150'
uci set dhcp.trusted.leasetime='12h'
uci add_list dhcp.trusted.dhcp_option='6,10.10.10.11'

uci -q delete dhcp.iot || true
uci set dhcp.iot=dhcp
uci set dhcp.iot.interface='iot'
uci set dhcp.iot.start='100'
uci set dhcp.iot.limit='150'
uci set dhcp.iot.leasetime='12h'
uci add_list dhcp.iot.dhcp_option='6,10.10.10.11'

# 6. Configure Zone Firewall & Family LAN (192.168.1.0/24) Isolation
uci set firewall.@zone[0].name='infra'
uci set firewall.@zone[0].network='lan'
uci set firewall.@zone[0].input='ACCEPT'
uci set firewall.@zone[0].output='ACCEPT'
uci set firewall.@zone[0].forward='REJECT'

uci -q delete firewall.zone_trusted || true
uci set firewall.zone_trusted=zone
uci set firewall.zone_trusted.name='trusted'
uci add_list firewall.zone_trusted.network='trusted'
uci set firewall.zone_trusted.input='ACCEPT'
uci set firewall.zone_trusted.output='ACCEPT'
uci set firewall.zone_trusted.forward='REJECT'

uci -q delete firewall.zone_iot || true
uci set firewall.zone_iot=zone
uci set firewall.zone_iot.name='iot'
uci add_list firewall.zone_iot.network='iot'
uci set firewall.zone_iot.input='REJECT'
uci set firewall.zone_iot.output='ACCEPT'
uci set firewall.zone_iot.forward='REJECT'

# Forwardings: trusted -> infra, iot, wan | infra -> wan | iot -> wan
uci -q delete firewall.fwd_trusted_infra || true
uci set firewall.fwd_trusted_infra=forwarding
uci set firewall.fwd_trusted_infra.src='trusted'
uci set firewall.fwd_trusted_infra.dest='infra'

uci -q delete firewall.fwd_trusted_iot || true
uci set firewall.fwd_trusted_iot=forwarding
uci set firewall.fwd_trusted_iot.src='trusted'
uci set firewall.fwd_trusted_iot.dest='iot'

uci -q delete firewall.fwd_trusted_wan || true
uci set firewall.fwd_trusted_wan=forwarding
uci set firewall.fwd_trusted_wan.src='trusted'
uci set firewall.fwd_trusted_wan.dest='wan'

uci -q delete firewall.fwd_iot_wan || true
uci set firewall.fwd_iot_wan=forwarding
uci set firewall.fwd_iot_wan.src='iot'
uci set firewall.fwd_iot_wan.dest='wan'

# Rule 1: Drop all Lab traffic to Family LAN 192.168.1.0/24
uci -q delete firewall.block_family_lan || true
uci set firewall.block_family_lan=rule
uci set firewall.block_family_lan.name='Block-Lab-to-Family-LAN'
uci set firewall.block_family_lan.src='*'
uci set firewall.block_family_lan.dest='wan'
uci set firewall.block_family_lan.dest_ip='192.168.1.0/24'
uci set firewall.block_family_lan.proto='all'
uci set firewall.block_family_lan.target='DROP'

# Rule 2: Allow trusted & iot DNS to Pi-hole (10.10.10.11:53)
uci -q delete firewall.allow_pihole_dns || true
uci set firewall.allow_pihole_dns=rule
uci set firewall.allow_pihole_dns.name='Allow-DNS-to-PiHole'
uci add_list firewall.allow_pihole_dns.src='trusted'
uci add_list firewall.allow_pihole_dns.src='iot'
uci set firewall.allow_pihole_dns.dest='infra'
uci set firewall.allow_pihole_dns.dest_ip='10.10.10.11'
uci set firewall.allow_pihole_dns.dest_port='53'
uci set firewall.allow_pihole_dns.proto='tcp udp'
uci set firewall.allow_pihole_dns.target='ACCEPT'

# Rule 3: Block IoT from external DNS (53/853)
uci -q delete firewall.block_iot_ext_dns || true
uci set firewall.block_iot_ext_dns=rule
uci set firewall.block_iot_ext_dns.name='Block-IoT-External-DNS'
uci set firewall.block_iot_ext_dns.src='iot'
uci set firewall.block_iot_ext_dns.dest='wan'
uci set firewall.block_iot_ext_dns.dest_port='53 853'
uci set firewall.block_iot_ext_dns.proto='tcp udp'
uci set firewall.block_iot_ext_dns.target='REJECT'

# 7. Configure Wi-Fi: Lab-IoT (radio0 2.4GHz) & Lab-Trusted (radio1 5GHz)
uci set wireless.radio0.disabled='0'
uci set wireless.radio0.country='VN'
uci set wireless.default_radio0.network='iot'
uci set wireless.default_radio0.ssid='Lab-IoT'
uci set wireless.default_radio0.encryption='psk2+ccmp'
uci set wireless.default_radio0.key="$PASS_IOT"
uci set wireless.default_radio0.isolate='1'

uci set wireless.radio1.disabled='0'
uci set wireless.radio1.country='VN'
uci set wireless.default_radio1.network='trusted'
uci set wireless.default_radio1.ssid='Lab-Trusted'
uci set wireless.default_radio1.encryption='sae-mixed'
uci set wireless.default_radio1.key="$PASS_TRUSTED"

uci commit
echo "All settings committed! Rebooting router now..."
reboot
EOF
sh /tmp/setup-nr3053.sh
