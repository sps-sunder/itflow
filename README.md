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

## atlas/itflow-asset-push

Pushes a client's Proxmox host (type **Server**) and its VMs (type **Virtual Machine**, linked to the host) into ITFlow as assets. Runs on the Atlas automation VM as a dedicated service user through a sudo launcher; the agent never sees a credential.

- Reads Proxmox through a read-only API token (`atlas@pve!itflow`, role `PVEAuditor`), with the host certificate pinned by SHA-256.
- Calls only ITFlow's `assets/read.php`, `assets/create.php` and `assets/update.php`, with the key in the `X-API-Key` header.
- Dry run by default. Writes only with `--apply`, which must be the first argument.
- Matches by asset name, then primary MAC. More than one match, a match of another type, or an archived match stops the run.
- Never blanks a field. Make, model, serial, description and status are only filled when empty. Atlas's own facts go in a marked block inside Notes, and the rest of Notes is left alone. Templates are skipped.

```bash
sudo -n -u mcp-itflow-assets /opt/mcp/bin/itflow-asset-push <client-slug> <host> --vms           # dry run
sudo -n -u mcp-itflow-assets /opt/mcp/bin/itflow-asset-push --apply <client-slug> <host> --vms   # write
```

Install: `sudo bash atlas/install-itflow-asset-push.sh` from a reviewed checkout, then fill `/etc/mcp/itflow-assets.env`, `/etc/mcp/itflow-assets/clients.conf` and one `/etc/mcp/itflow-assets/pve/<host>.env` per host (see `atlas/pve-host.env.example`).
