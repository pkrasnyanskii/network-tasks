#!/usr/bin/env bash
# Task 3 — SSH key setup on Linux/Mac
# Usage: ./setup_ssh.sh <user> <host>
set -euo pipefail

REMOTE_USER="${1:?Usage: $0 <user> <host>}"
REMOTE_HOST="${2:?Usage: $0 <user> <host>}"
KEY="$HOME/.ssh/id_ed25519"

echo "==> Generating SSH key (Ed25519)"
if [ ! -f "$KEY" ]; then
    ssh-keygen -t ed25519 -C "$REMOTE_USER@$REMOTE_HOST" -f "$KEY" -N ""
    echo "Key created: $KEY"
else
    echo "Key already exists: $KEY (skipping)"
fi

echo "==> Copying public key to ${REMOTE_USER}@${REMOTE_HOST}"
ssh-copy-id -i "$KEY.pub" "${REMOTE_USER}@${REMOTE_HOST}"

echo "==> Testing passwordless login"
if ssh -o BatchMode=yes "${REMOTE_USER}@${REMOTE_HOST}" "echo OK" | grep -q OK; then
    echo "SUCCESS — passwordless SSH works."
else
    echo "FAILED — check ~/.ssh/authorized_keys on the server."
    exit 1
fi

echo "==> Git SSH key setup"
GIT_KEY="$HOME/.ssh/id_ed25519_git"
if [ ! -f "$GIT_KEY" ]; then
    ssh-keygen -t ed25519 -C "git-key" -f "$GIT_KEY" -N ""
fi

eval "$(ssh-agent -s)"
ssh-add "$GIT_KEY"

echo ""
echo "Add this key to GitHub → Settings → SSH keys:"
echo ""
cat "$GIT_KEY.pub"

# Write ~/.ssh/config entry for GitHub
CONFIG="$HOME/.ssh/config"
if ! grep -q "github.com" "$CONFIG" 2>/dev/null; then
    cat >> "$CONFIG" <<EOF

Host github.com
  HostName github.com
  User git
  IdentityFile $GIT_KEY
  IdentitiesOnly yes
EOF
    echo "Added GitHub entry to $CONFIG"
fi

echo ""
echo "Done."
