#!/bin/bash
# itflow-asset-info.sh - read-only. Prints Proxmox host (and optionally its VMs) in
# ITFlow "New Asset" field order. Run as root on the Proxmox host:
#   bash itflow-asset-info.sh          # host only
#   bash itflow-asset-info.sh --vms    # host + every VM
# Changes nothing. No secrets are read or printed.

dmi() { cat "/sys/class/dmi/id/$1" 2>/dev/null | sed 's/[[:space:]]*$//'; }
val() { [ -n "$1" ] && echo "$1" || echo "(unknown)"; }

echo "=== HOST: $(hostname -f 2>/dev/null || hostname) ==="
echo "-- Details tab"
echo "Type:             Server"
echo "Make:             $(val "$(dmi sys_vendor)")"
MODEL="$(dmi product_name)"; [ -n "$(dmi product_version)" ] && [ "$(dmi product_version)" != "Not Specified" ] && MODEL="$MODEL ($(dmi product_version))"
echo "Model:            $(val "$MODEL")"
SERIAL="$(dmi product_serial)"
case "$SERIAL" in ""|"Default string"|"To be filled by O.E.M."|"Not Specified"|0*) SERIAL="$(dmi board_serial)";; esac
echo "Serial number:    $(val "$SERIAL")"
. /etc/os-release
PVE="$(pveversion 2>/dev/null | cut -d/ -f2)"
echo "Operating system: Proxmox VE ${PVE:-?} ($PRETTY_NAME, kernel $(uname -r))"
CPU="$(lscpu | sed -n 's/^Model name:[[:space:]]*//p' | head -1)"
SOCK="$(lscpu | sed -n 's/^Socket(s):[[:space:]]*//p')"; CORES="$(lscpu | sed -n 's/^Core(s) per socket:[[:space:]]*//p')"
echo "CPU:              $CPU (${SOCK:-1}x${CORES:-?} cores, $(nproc) threads)"
echo "RAM (GB):         $(awk '/MemTotal/{printf "%d", ($2/1048576)+0.5}' /proc/meminfo)"
STOR="$(lsblk -dn -b -o NAME,SIZE,ROTA,TRAN,MODEL -e 7,11,251,252,253 2>/dev/null | awk '{
  if ($2<1000000000) next; gb=$2/1000000000; size=(gb>=1000)?sprintf("%.1f TB",gb/1000):sprintf("%d GB",gb);
  kind=($1 ~ /^nvme/)?"NVMe SSD":($3=="0"?"SSD":"HDD");
  model=""; for(i=5;i<=NF;i++) model=model" "$i;
  printf "%s%s %s%s", sep, size, kind, model; sep=", " }')"
echo "Storage:          $(val "$STOR")"
echo
echo "-- Network tab"
BR="$(ip -4 route show default | awk '{print $5; exit}')"
echo "Primary interface: $BR"
echo "IP:               $(ip -4 -o addr show dev "$BR" | awk '{print $4}' | head -1)"
echo "Gateway:          $(ip -4 route show default | awk '{print $3; exit}')"
PHY="$BR"; [ -d "/sys/class/net/$BR/brif" ] && PHY="$(ls "/sys/class/net/$BR/brif" | grep -v -E '^(tap|fwpr|veth)' | head -1)"
echo "MAC:              $(cat "/sys/class/net/${PHY:-$BR}/address" 2>/dev/null) (NIC ${PHY:-$BR})"
command -v tailscale >/dev/null && echo "Tailscale IP:     $(tailscale ip -4 2>/dev/null | head -1)"
echo "Web UI:           https://$(ip -4 -o addr show dev "$BR" | awk '{print $4}' | cut -d/ -f1 | head -1):8006"

if [ "$1" = "--vms" ] && command -v qm >/dev/null; then
  for id in $(qm list | awk 'NR>1{print $1}'); do
    CFG="$(qm config "$id" 2>/dev/null)"
    NAME="$(echo "$CFG" | sed -n 's/^name: //p')"
    echo; echo "=== VM $id: $NAME ==="
    echo "Type:             Virtual Machine$(echo "$CFG" | grep -q '^template: 1' && echo ' (TEMPLATE)')"
    echo "Make / Model:     Proxmox VE / QEMU VM $id on $(hostname)"
    echo "Serial number:    $(echo "$CFG" | sed -n 's/^smbios1:.*uuid=\([^,]*\).*/\1/p') (SMBIOS UUID)"
    echo "CPU:              $(( $(echo "$CFG" | sed -n 's/^sockets: //p' | grep . || echo 1) * $(echo "$CFG" | sed -n 's/^cores: //p' | grep . || echo 1) )) vCPU"
    echo "RAM (GB):         $(( $(echo "$CFG" | sed -n 's/^memory: //p' | grep . || echo 0) / 1024 ))"
    echo "Storage:          $(echo "$CFG" | grep -E '^(scsi|virtio|sata|ide)[0-9]+:' | grep -v media=cdrom | sed -n 's/.*size=\([^,]*\).*/\1/p' | paste -sd, -)"
    echo "MAC:              $(echo "$CFG" | sed -n 's/^net0:[^=]*=\([0-9A-Fa-f:]\{17\}\).*/\1/p')"
    GA="$(qm guest cmd "$id" network-get-interfaces 2>/dev/null | grep -o '"ip-address" *: *"[0-9.]*"' | grep -o '[0-9.]*"$' | tr -d '"' | grep -v -E '^(127\.|172\.1[7-9]\.)' | paste -sd, -)"
    echo "IP:               ${GA:-(guest agent not answering; check inside the VM)}"
    echo "OS:               (check inside the VM: grep PRETTY /etc/os-release)"
  done
fi
