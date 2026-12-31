#!/usr/bin/env bash
set -euo pipefail

# Automates persistent NAT forwarding on a Proxmox host using Wi-Fi WAN.
# Run as root on the Proxmox host.
WAN_IFACE="${WAN_IFACE:-wlo1}"
NAT_BRIDGE="${NAT_BRIDGE:-vmbr1}"
LXC_IP="${LXC_IP:-10.10.10.201}"
INTERFACES_FILE="/etc/network/interfaces"
RULES=(
  "iptables -t nat -A PREROUTING -i ${WAN_IFACE} -p tcp --dport 2222 -j DNAT --to ${LXC_IP}:22"
  "iptables -t nat -A PREROUTING -i ${WAN_IFACE} -p tcp --dport 8000 -j DNAT --to ${LXC_IP}:8000"
  "iptables -t nat -A PREROUTING -i ${WAN_IFACE} -p tcp --dport 8080 -j DNAT --to ${LXC_IP}:8080"
  "iptables -A FORWARD -i ${WAN_IFACE} -o ${NAT_BRIDGE} -p tcp --syn -m conntrack --ctstate NEW -j ACCEPT"
  "iptables -A FORWARD -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT"
)

echo "Applying live iptables forwarding rules (${WAN_IFACE} -> ${LXC_IP})..."
for rule in "${RULES[@]}"; do
  check_rule="${rule/-A /-C }"
  if ! eval "${check_rule}" 2>/dev/null; then
    eval "${rule}"
    echo "  Added: ${rule}"
  else
    echo "  Already active: ${rule}"
  fi
done

MARKER="# Persistent port forwards for honcho-local (${LXC_IP})"
if grep -qF "$MARKER" "$INTERFACES_FILE"; then
  echo "Persistent rules already exist in ${INTERFACES_FILE}. Skipping file update."
else
  echo "Appending post-up rules to ${INTERFACES_FILE}..."
  {
    echo
    echo "$MARKER"
    for rule in "${RULES[@]}"; do
      echo "post-up ${rule}"
    done
  } >> "$INTERFACES_FILE"
  echo "Saved persistent rules to ${INTERFACES_FILE}."
fi
echo "Done! Ports 2222 (SSH), 8000 (Honcho API), and 8080 (OpenConcho) are now forwarded."
