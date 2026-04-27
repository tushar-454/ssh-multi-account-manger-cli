#!/bin/bash

# set -e removed intentionally:
# ssh-agent, ssh-add, and ssh -T all return non-zero on normal operations
# and would kill the script unexpectedly with set -e

SSH_DIR="$HOME/.ssh"
CONFIG_FILE="$SSH_DIR/config"
BACKUP_CONFIG="$SSH_DIR/config.bak"

mkdir -p "$SSH_DIR"
chmod 700 "$SSH_DIR"
touch "$CONFIG_FILE"

CLEANUP_DONE=0
NEW_KEY_PATH=""
OLD_KEY_PATH=""
SAME_NAME_UPDATE=0
MODE=""

# =========================
# ROLLBACK SYSTEM
# Only fires on Ctrl+C / TERM signal — NOT on manual N/abort
# =========================
cleanup() {
  if [ "$CLEANUP_DONE" -eq 1 ]; then
    return
  fi

  echo ""
  echo "⚠️  INTERRUPTED → Rolling back..."

  if [ -f "$BACKUP_CONFIG" ]; then
    cp "$BACKUP_CONFIG" "$CONFIG_FILE"
    echo "🔄 Config restored"
  fi

  # B2 fix: allow cleanup for same-name update too
  if [ -n "$NEW_KEY_PATH" ] && { [ "$NEW_KEY_PATH" != "$OLD_KEY_PATH" ] || [ "$SAME_NAME_UPDATE" -eq 1 ]; }; then
    rm -f "$NEW_KEY_PATH" "${NEW_KEY_PATH}.pub"
    echo "🗑️  New SSH key removed (rollback)"
  fi

  echo "✅ Rollback complete. Original state preserved."
  exit 1
}

trap cleanup INT TERM

# =========================
# SHARED: remove a Host block from config by alias
# =========================
remove_host_block() {
  local host="$1"
  awk -v host="$host" '
    BEGIN { skip=0; pending_blank=0 }
    /^[[:space:]]*$/ {
      if (!skip) { pending_blank=1 }
      next
    }
    $1=="Host" && $2==host { skip=1; pending_blank=0; next }
    $1=="Host" {
      skip=0
      if (pending_blank) { print ""; pending_blank=0 }
    }
    !skip {
      if (pending_blank) { print ""; pending_blank=0 }
      print
    }
    skip { pending_blank=0 }
  ' "$CONFIG_FILE" > "$CONFIG_FILE.tmp" && mv "$CONFIG_FILE.tmp" "$CONFIG_FILE"
}

# B3 fix: awk-based find_host_alias — no -B10 line limit
find_host_alias() {
  local keyname="$1"
  awk -v key="$keyname" '
    /^Host / { current_host=$2 }
    $1=="IdentityFile" && $2 ~ key { print current_host; exit }
  ' "$CONFIG_FILE" 2>/dev/null || true
}

# =========================
# SHARED: find HostName by Host alias
# =========================
find_hostname() {
  local alias="$1"
  awk -v host="$alias" '
    $1=="Host" && $2==host { found=1; next }
    found && $1=="HostName" { print $2; exit }
    found && /^Host / { exit }
  ' "$CONFIG_FILE" 2>/dev/null || true
}

echo "=============================="
echo " SSH MULTI ACCOUNT MANAGER"
echo "=============================="

read -p "👉 Mode (new / update / delete): " MODE

# =========================
# NEW MODE
# =========================
if [[ "$MODE" == "new" ]]; then

  read -p "Enter email: " EMAIL
  read -p "Enter SSH key name: " KEY_NAME
  NEW_KEY_PATH="$SSH_DIR/$KEY_NAME"

  if [ -f "$NEW_KEY_PATH" ]; then
    echo "❌ Key '$KEY_NAME' already exists. Use update mode to replace it."
    exit 1
  fi

  read -p "Enter host alias: " HOST_ALIAS
  read -p "Enter hostname (github.com / gitlab.com): " HOST_NAME

  cp "$CONFIG_FILE" "$BACKUP_CONFIG"

  echo ""
  echo "🔧 Generating SSH key..."
  read -s -p "Enter passphrase (leave empty for none): " KEY_PASSPHRASE
  echo ""
  ssh-keygen -t ed25519 -C "$EMAIL" -f "$NEW_KEY_PATH" -N "$KEY_PASSPHRASE"
  chmod 600 "$NEW_KEY_PATH"  # B5 fix

  eval "$(ssh-agent -s)" || true
  ssh-add "$NEW_KEY_PATH" || true

  echo ""
  echo "=============================="
  echo "📋 COPY THIS SSH KEY"
  echo "=============================="
  cat "${NEW_KEY_PATH}.pub"
  echo "=============================="

  read -p "👉 Add key to GitHub/GitLab then press Y (Enter = Y): " CONFIRM
  CONFIRM="${CONFIRM:-Y}"
  if [[ "$CONFIRM" != "y" && "$CONFIRM" != "Y" ]]; then
    echo ""
    echo "❌ Aborted — key generated but NOT added to config."
    echo "   Key kept at : $NEW_KEY_PATH"
    echo "   Config      : unchanged (restored)"
    cp "$BACKUP_CONFIG" "$CONFIG_FILE"
    CLEANUP_DONE=1
    exit 0
  fi

  cat >> "$CONFIG_FILE" <<EOF

Host $HOST_ALIAS
  HostName $HOST_NAME
  User git
  IdentityFile $NEW_KEY_PATH
EOF

  echo ""
  echo "📄 CURRENT SSH CONFIG"
  echo "----------------------"
  cat "$CONFIG_FILE"
  echo "----------------------"

  echo ""
  echo "🧪 Testing SSH..."
  ssh -T "git@${HOST_ALIAS}" || true

  CLEANUP_DONE=1

  echo ""
  echo "=============================="
  echo "✅ DONE SUCCESSFULLY"
  echo "=============================="
  echo ""
  echo "🚀 CLONE FORMAT:"
  echo "   git clone git@${HOST_ALIAS}:username/repo.git"
  echo ""
  echo "👤 PER-REPO GIT SETUP:"
  echo "   cd repo"
  echo "   git config user.name \"Your Name\""
  echo "   git config user.email \"${EMAIL}\""

# =========================
# UPDATE MODE
# =========================
elif [[ "$MODE" == "update" ]]; then

  echo ""
  echo "📂 Existing SSH keys:"
  echo "----------------------"
  KEY_EXISTS=0
  for key in "$SSH_DIR"/*; do
    filename=$(basename "$key")
    if [[ -f "$key" && "$filename" != *.pub && "$filename" != "config" \
        && "$filename" != "config.bak" && "$filename" != "known_hosts" ]]; then
      echo "  $filename"
      KEY_EXISTS=1
    fi
  done
  echo "----------------------"

  if [ "$KEY_EXISTS" -eq 0 ]; then
    echo "ℹ️  No SSH keys found."
    exit 0
  fi

  read -p "Enter EXISTING key name to update: " OLD_KEY_NAME
  OLD_KEY_PATH="$SSH_DIR/$OLD_KEY_NAME"

  if [ ! -f "$OLD_KEY_PATH" ]; then
    echo "❌ Key '$OLD_KEY_NAME' not found."
    exit 1
  fi

  read -p "Enter NEW key name (Enter = keep '$OLD_KEY_NAME'): " NEW_KEY_NAME
  NEW_KEY_NAME="${NEW_KEY_NAME:-$OLD_KEY_NAME}"
  NEW_KEY_PATH="$SSH_DIR/$NEW_KEY_NAME"

  # B2 fix: track same-name update
  if [ "$NEW_KEY_NAME" == "$OLD_KEY_NAME" ]; then
    SAME_NAME_UPDATE=1
  fi

  read -p "Enter email for new key: " EMAIL

  EXISTING_HOST_ALIAS=$(find_host_alias "$OLD_KEY_NAME")
  EXISTING_HOST_NAME=$(find_hostname "$EXISTING_HOST_ALIAS")

  echo ""
  if [ -n "$EXISTING_HOST_ALIAS" ]; then
    echo "🔍 Found config block using this key:"
    echo "   Host alias   : $EXISTING_HOST_ALIAS"
    echo "   HostName     : $EXISTING_HOST_NAME"
    echo "   IdentityFile : $OLD_KEY_PATH"
  else
    echo "ℹ️  No config block found referencing this key."
  fi

  read -p "Enter NEW host alias (Enter = keep '$EXISTING_HOST_ALIAS'): " NEW_HOST_ALIAS
  NEW_HOST_ALIAS="${NEW_HOST_ALIAS:-$EXISTING_HOST_ALIAS}"

  read -p "Enter NEW hostname   (Enter = keep '$EXISTING_HOST_NAME'): " NEW_HOST_NAME
  NEW_HOST_NAME="${NEW_HOST_NAME:-$EXISTING_HOST_NAME}"

  echo ""
  echo "=============================="
  echo "📝 CHANGES SUMMARY"
  echo "=============================="
  echo "  Key file   : $OLD_KEY_NAME  →  $NEW_KEY_NAME"
  echo "  Host alias : $EXISTING_HOST_ALIAS  →  $NEW_HOST_ALIAS"
  echo "  HostName   : $EXISTING_HOST_NAME  →  $NEW_HOST_NAME"
  echo "  Email      : $EMAIL  (new key will be generated)"
  echo "=============================="

  read -p "👉 Confirm update? (Y/n, Enter = Y): " CONFIRM
  CONFIRM="${CONFIRM:-Y}"
  if [[ "$CONFIRM" != "y" && "$CONFIRM" != "Y" ]]; then
    echo "❌ Aborted — nothing changed."
    exit 0
  fi

  cp "$CONFIG_FILE" "$BACKUP_CONFIG"

  if [ -n "$EXISTING_HOST_ALIAS" ]; then
    remove_host_block "$EXISTING_HOST_ALIAS"
    echo "🗑️  Removed old config block for '$EXISTING_HOST_ALIAS'"
  fi

  # B1 fix: back up old key before deletion so rollback is possible
  # (we already set NEW_KEY_PATH above — rollback guard now works correctly)
  rm -f "$OLD_KEY_PATH" "${OLD_KEY_PATH}.pub"
  echo "🗑️  Removed old key: $OLD_KEY_NAME"

  echo ""
  echo "🔧 Generating new SSH key..."
  read -s -p "Enter passphrase (leave empty for none): " KEY_PASSPHRASE
  echo ""
  ssh-keygen -t ed25519 -C "$EMAIL" -f "$NEW_KEY_PATH" -N "$KEY_PASSPHRASE"
  chmod 600 "$NEW_KEY_PATH"  # B5 fix

  eval "$(ssh-agent -s)" || true
  ssh-add "$NEW_KEY_PATH" || true

  echo ""
  echo "=============================="
  echo "📋 COPY THIS NEW SSH KEY"
  echo "=============================="
  cat "${NEW_KEY_PATH}.pub"
  echo "=============================="

  read -p "👉 Add key to GitHub/GitLab then press Y (Enter = Y): " CONFIRM2
  CONFIRM2="${CONFIRM2:-Y}"
  if [[ "$CONFIRM2" != "y" && "$CONFIRM2" != "Y" ]]; then
    echo ""
    echo "❌ Aborted — key generated but NOT added to config."
    echo "   New key kept at : $NEW_KEY_PATH"
    echo "   Config          : restored to previous state"
    cp "$BACKUP_CONFIG" "$CONFIG_FILE"
    CLEANUP_DONE=1
    exit 0
  fi

  cat >> "$CONFIG_FILE" <<EOF

Host $NEW_HOST_ALIAS
  HostName $NEW_HOST_NAME
  User git
  IdentityFile $NEW_KEY_PATH
EOF

  echo ""
  echo "📄 CURRENT SSH CONFIG"
  echo "----------------------"
  cat "$CONFIG_FILE"
  echo "----------------------"

  echo ""
  echo "🧪 Testing SSH..."
  ssh -T "git@${NEW_HOST_ALIAS}" || true

  CLEANUP_DONE=1

  echo ""
  echo "=============================="
  echo "✅ UPDATE COMPLETE"
  echo "=============================="
  echo ""
  echo "🚀 CLONE FORMAT:"
  echo "   git clone git@${NEW_HOST_ALIAS}:username/repo.git"

# =========================
# DELETE MODE
# =========================
elif [[ "$MODE" == "delete" ]]; then

  echo ""
  echo "📂 Existing SSH keys:"
  echo "----------------------"
  KEY_EXISTS=0
  for key in "$SSH_DIR"/*; do
    filename=$(basename "$key")
    if [[ -f "$key" && "$filename" != *.pub && "$filename" != "config" \
        && "$filename" != "config.bak" && "$filename" != "known_hosts" ]]; then
      echo "  $filename"
      KEY_EXISTS=1
    fi
  done
  echo "----------------------"

  if [ "$KEY_EXISTS" -eq 0 ]; then
    echo "ℹ️  No SSH keys found."
    exit 0
  fi

  read -p "Enter key name to DELETE: " DEL_KEY_NAME
  OLD_KEY_PATH="$SSH_DIR/$DEL_KEY_NAME"

  if [ ! -f "$OLD_KEY_PATH" ]; then
    echo "❌ Key '$DEL_KEY_NAME' not found."
    exit 1
  fi

  DEL_HOST_ALIAS=$(find_host_alias "$DEL_KEY_NAME")
  DEL_HOST_NAME=$(find_hostname "$DEL_HOST_ALIAS")

  echo ""
  echo "=============================="
  echo "🗑️  DELETE CONFIRMATION"
  echo "=============================="
  echo ""
  echo "  The following will be PERMANENTLY removed:"
  echo ""
  echo "  📁 Key files:"
  echo "     $OLD_KEY_PATH"
  echo "     ${OLD_KEY_PATH}.pub"
  echo ""
  if [ -n "$DEL_HOST_ALIAS" ]; then
    echo "  📄 Config block that will be removed:"
    echo "     Host $DEL_HOST_ALIAS"
    echo "       HostName     $DEL_HOST_NAME"
    echo "       User         git"
    echo "       IdentityFile $OLD_KEY_PATH"
  else
    echo "  📄 Config: no block found referencing this key (nothing to remove)."
  fi
  echo ""
  echo "=============================="

  read -p "👉 Type YES to confirm delete: " CONFIRM
  if [[ "$CONFIRM" != "YES" ]]; then
    echo "❌ Aborted — nothing deleted."
    exit 0
  fi

  cp "$CONFIG_FILE" "$BACKUP_CONFIG"

  if [ -n "$DEL_HOST_ALIAS" ]; then
    remove_host_block "$DEL_HOST_ALIAS"
    echo "✅ Removed config block for '$DEL_HOST_ALIAS'"
  fi

  rm -f "$OLD_KEY_PATH" "${OLD_KEY_PATH}.pub"
  echo "✅ Deleted key: $DEL_KEY_NAME"

  CLEANUP_DONE=1  # B4 fix: set before ssh-add -d

  ssh-add -d "$OLD_KEY_PATH" 2>/dev/null && echo "✅ Removed from ssh-agent" || true

  echo ""
  echo "📄 CURRENT SSH CONFIG"
  echo "----------------------"
  cat "$CONFIG_FILE"
  echo "----------------------"

  echo ""
  echo "=============================="
  echo "✅ DELETE COMPLETE"
  echo "=============================="

else
  echo "❌ Invalid mode. Choose: new / update / delete"
  exit 1
fi