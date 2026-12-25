#!/usr/bin/env bash
set -euo pipefail

# Xcode Cloud executes ci_scripts/ci_post_clone.sh after cloning the repository.
REPO_ROOT="${CI_PRIMARY_REPOSITORY_PATH:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
cd "$REPO_ROOT"

echo "==> [Xcode Cloud] Repository root: $REPO_ROOT"

# Ensure Homebrew paths are available in non-interactive Xcode Cloud shells.
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
export HOMEBREW_NO_AUTO_UPDATE=1

# 1. Install xcodegen via Homebrew if not already installed.
if ! command -v xcodegen >/dev/null 2>&1; then
  echo "==> Installing xcodegen via Homebrew..."
  brew install xcodegen
else
  echo "==> xcodegen already installed: $(xcodegen --version)"
fi

# Helper: safely decode a base64-encoded plist from an environment variable.
decode_base64_plist() {
  local env_name="$1"
  local dest_path="$2"
  local raw_val="${!env_name:-}"

  if [ -n "$raw_val" ]; then
    echo "==> Decoding $env_name -> $dest_path"
    mkdir -p "$(dirname "$dest_path")"
    PLIST_OUT="$dest_path" PLIST_ENV="$env_name" python3 - <<'PY'
import base64
import os

raw = "".join(os.environ[os.environ["PLIST_ENV"]].split())
with open(os.environ["PLIST_OUT"], "wb") as f:
    f.write(base64.b64decode(raw))
PY
    if [ ! -s "$dest_path" ]; then
      echo "::error::$dest_path is empty after Base64 decoding $env_name." >&2
      exit 1
    fi
    if command -v plutil >/dev/null 2>&1; then
      plutil -lint "$dest_path"
    fi
  else
    echo "==> Skipping $dest_path ($env_name is not set)"
  fi
}

# 2. Decode Firebase GoogleService-Info.plist files when env vars are present.
decode_base64_plist "GOOGLE_SERVICE_INFO_PLIST_BASE64" "Apps/YabaPassenger/Resources/GoogleService-Info.plist"
decode_base64_plist "CAPTAIN_FIREBASE_PLIST_BASE64" "Apps/YabaCaptain/Resources/GoogleService-Info.plist"

# 3. Configure ~/.netrc for api.mapbox.com using MAPBOX_DOWNLOADS_TOKEN if present.
if [ -n "${MAPBOX_DOWNLOADS_TOKEN:-}" ]; then
  echo "==> Configuring ~/.netrc for api.mapbox.com"
  NETRC_PATH="$HOME/.netrc"
  if [ -f "$NETRC_PATH" ]; then
    python3 - <<'PY'
import os
import re

path = os.path.expanduser("~/.netrc")
with open(path, "r", encoding="utf-8", errors="ignore") as f:
    content = f.read()
content = re.sub(r"(?ms)^machine\s+api\.mapbox\.com\b.*?(?=^machine\s|\Z)", "", content)
cleaned = content.rstrip()
with open(path, "w", encoding="utf-8") as f:
    f.write((cleaned + "\n") if cleaned else "")
PY
  fi
  cat >> "$NETRC_PATH" <<EOF
machine api.mapbox.com
login mapbox
password $MAPBOX_DOWNLOADS_TOKEN
EOF
  chmod 600 "$NETRC_PATH"
else
  echo "==> Skipping ~/.netrc setup (MAPBOX_DOWNLOADS_TOKEN is not set)"
fi

# 4. Inject MAPBOX_ACCESS_TOKEN into both Info.plists when present.
# project.yml defines MAPBOX_ACCESS_TOKEN: "" by default, which overrides env vars in $(MAPBOX_ACCESS_TOKEN).
inject_mapbox_token() {
  local plist_path="$1"
  if [ -f "$plist_path" ]; then
    echo "==> Injecting MAPBOX_ACCESS_TOKEN into $plist_path"
    if /usr/libexec/PlistBuddy -c "Print :MBXAccessToken" "$plist_path" >/dev/null 2>&1; then
      /usr/libexec/PlistBuddy -c "Set :MBXAccessToken $MAPBOX_ACCESS_TOKEN" "$plist_path"
    else
      /usr/libexec/PlistBuddy -c "Add :MBXAccessToken string $MAPBOX_ACCESS_TOKEN" "$plist_path"
    fi
  fi
}

if [ -n "${MAPBOX_ACCESS_TOKEN:-}" ]; then
  inject_mapbox_token "Apps/YabaPassenger/Info.plist"
  inject_mapbox_token "Apps/YabaCaptain/Info.plist"
else
  echo "==> Skipping MBXAccessToken injection (MAPBOX_ACCESS_TOKEN is not set)"
fi

# 5. Generate YABAH.xcodeproj from project.yml (with YabaCore / Swift 5.10 intact).
echo "==> Running xcodegen generate from $REPO_ROOT..."
xcodegen generate

echo "==> ci_post_clone.sh completed successfully."
