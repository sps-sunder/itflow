#!/bin/bash
# Install itflow-asset-push on Atlas. Run as atlas-admin from a checkout of this repo at a reviewed commit:
#   sudo bash atlas/install-itflow-asset-push.sh
# Safe to re-run: it never overwrites existing secret files, only the script, launcher, sudo rule and permission rules.
set -euo pipefail
cd "$(dirname "$0")"
SVC=mcp-itflow-assets
S=/etc/claude-code/managed-settings.json
command -v python3 >/dev/null || { echo "python3 missing: apt-get install -y python3"; exit 1; }
command -v jq >/dev/null || { echo "jq missing: apt-get install -y jq"; exit 1; }

# 1. Service user (no login, no home)
id "$SVC" >/dev/null 2>&1 || useradd --system --no-create-home --shell /usr/sbin/nologin "$SVC"

# 2. Script, pinned copy, root-owned
install -d -m 755 -o root -g root /opt/mcp/itflow-assets /opt/mcp/bin
install -m 755 -o root -g root itflow-asset-push /opt/mcp/itflow-assets/itflow-asset-push
git -C .. rev-parse HEAD > /opt/mcp/itflow-assets/COMMIT 2>/dev/null || true

# 3. Launcher: clean environment, isolated Python
cat > /opt/mcp/bin/itflow-asset-push <<'L'
#!/bin/bash
exec /usr/bin/env -i PATH=/usr/bin:/bin LANG=C.UTF-8 /usr/bin/python3 -I /opt/mcp/itflow-assets/itflow-asset-push "$@"
L
chown root:root /opt/mcp/bin/itflow-asset-push; chmod 755 /opt/mcp/bin/itflow-asset-push

# 4. sudo rule: claude may run only that launcher, only as the service user
echo "claude ALL=($SVC) NOPASSWD: /opt/mcp/bin/itflow-asset-push" > /etc/sudoers.d/$SVC
chmod 440 /etc/sudoers.d/$SVC; visudo -cf /etc/sudoers.d/$SVC

# 5. Config skeletons (secrets typed in afterwards with sudo nano; never overwritten here)
install -d -m 750 -o root -g "$SVC" /etc/mcp/itflow-assets /etc/mcp/itflow-assets/pve
if [ ! -f /etc/mcp/itflow-assets.env ]; then
  printf '%s\n' '# ITFlow base URL, no trailing slash' 'ITFLOW_URL=https://CHANGE-ME' \
    '# API key of ITFlow user "Atlas (assets)" (key name atlas-itflow-assets)' 'ITFLOW_API_KEY=' \
    '# Host asset name = Proxmox node name + this suffix' 'HOST_NAME_SUFFIX=-sunder' > /etc/mcp/itflow-assets.env
fi
[ -f /etc/mcp/itflow-assets/clients.conf ] || printf '%s\n' '# <client-slug>=<ITFlow client_id>' > /etc/mcp/itflow-assets/clients.conf
chown root:"$SVC" /etc/mcp/itflow-assets.env /etc/mcp/itflow-assets/clients.conf
chmod 640 /etc/mcp/itflow-assets.env /etc/mcp/itflow-assets/clients.conf
find /etc/mcp/itflow-assets/pve -name '*.env' -exec chown root:"$SVC" {} + -exec chmod 640 {} +

# 6. Claude Code rules: dry runs allowed, --apply always asks, agent cannot read the config
B="sudo -n -u $SVC /opt/mcp/bin/itflow-asset-push"
cp "$S" "/root/managed-settings.json.bak.$(date +%Y%m%d-%H%M%S)"
jq --arg allow "Bash($B:*)" --arg ask "Bash($B --apply:*)" '
  .permissions.allow = ((.permissions.allow // []) + [$allow] | unique) |
  .permissions.ask   = ((.permissions.ask   // []) + [$ask]   | unique) |
  .permissions.deny  = ((.permissions.deny  // []) + ["Read(/etc/mcp/**)", "Edit(/etc/mcp/**)", "Edit(/opt/mcp/**)"] | unique)
' "$S" > /tmp/ms.new
jq -e . /tmp/ms.new >/dev/null && install -m 644 -o root -g root /tmp/ms.new "$S" && rm -f /tmp/ms.new

echo "Installed commit: $(cat /opt/mcp/itflow-assets/COMMIT 2>/dev/null || echo unknown)"
echo "Rules:"; jq -r '.permissions | to_entries[] | select(.value|type=="array") | .key as $k | .value[] | select(test("itflow-asset-push|/etc/mcp|/opt/mcp")) | "  \($k): \(.)"' "$S"
echo "Next: sudo nano /etc/mcp/itflow-assets.env, /etc/mcp/itflow-assets/clients.conf and /etc/mcp/itflow-assets/pve/<host>.env, then restart claude sessions."
