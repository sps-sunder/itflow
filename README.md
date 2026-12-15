# itflow (SPS ITFlow helper scripts)

## itflow-asset-info.sh

Read-only script that prints a Proxmox host's details (and optionally each VM's) in the same order as the ITFlow **New Asset** form, so a new build can be entered as an asset without hunting for values.

It reads only `/sys/class/dmi`, `/etc/os-release`, `lscpu`, `lsblk`, `ip`, `tailscale ip` and `qm config` / `qm guest cmd`. It changes nothing and prints no secrets.

## Use

On the Proxmox host, as root:

```bash
curl -fsSL https://raw.githubusercontent.com/sps-sunder/itflow/main/itflow-asset-info.sh -o /root/itflow-asset-info.sh
bash /root/itflow-asset-info.sh          # host only
bash /root/itflow-asset-info.sh --vms    # host plus one block per VM/template
```

## Output to ITFlow field mapping

| Output line | ITFlow tab / field |
|---|---|
| Type, Make, Model, Serial number, Operating system | Details |
| CPU, RAM (GB), Storage | Details > Server details |
| IP, Gateway, MAC | Network |
| Tailscale IP, Web UI | Notes |

Notes:
- Serial falls back to the board serial when the system serial is a placeholder (`Default string`, `To be filled by O.E.M.`). If both are blank, use the case sticker.
- VM blocks use the SMBIOS UUID as the serial and need the QEMU guest agent for the IP; otherwise check inside the VM.
- Storage lists physical disks over 1 GB (`NVMe SSD`, `SSD` or `HDD` from the rotational flag).
