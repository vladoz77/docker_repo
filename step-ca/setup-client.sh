#!/usr/bin/env bash
set -euo pipefail

CA_URL="${1:-${STEPCA_URL:-}}"
FINGERPRINT="${2:-${STEPCA_FINGERPRINT:-}}"
[ -n "$CA_URL" ] && [ -n "$FINGERPRINT" ] \
  || { echo "Usage: sudo $0 <ca-url> <root-fingerprint>"; exit 1; }
[ "$EUID" -eq 0 ] || { echo "Please run as root (sudo)"; exit 1; }

# --- Install step CLI ---
if ! command -v step >/dev/null; then
  case "$(uname -m)" in
    x86_64)  ARCH=amd64 ;;
    aarch64) ARCH=arm64 ;;
    *) echo "Unsupported arch $(uname -m)"; exit 1 ;;
  esac
  TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
  if command -v dnf >/dev/null; then
    URL="${STEP_CLI_URL:-https://dl.smallstep.com/cli/docs-cli-install/latest/step-cli_${ARCH}.rpm}"
    curl -fsSL -o "$TMP/step.rpm" "$URL"
    dnf install -y "$TMP/step.rpm"
  else
    URL="${STEP_CLI_URL:-https://dl.smallstep.com/cli/docs-cli-install/latest/step-cli_${ARCH}.deb}"
    curl -fsSL -o "$TMP/step.deb" "$URL"
    dpkg -i "$TMP/step.deb"
  fi
fi
step version | head -1

# --- Bootstrap for the invoking user ---
TARGET_USER="${SUDO_USER:-root}"
TARGET_HOME=$(getent passwd "$TARGET_USER" | cut -d: -f6)
run() { sudo -u "$TARGET_USER" env HOME="$TARGET_HOME" "$@"; }

run step ca bootstrap --ca-url "$CA_URL" --fingerprint "$FINGERPRINT" --force

# --- System trust (root скачан bootstrap'ом и сверен по отпечатку) ---
step certificate install --all "$TARGET_HOME/.step/certs/root_ca.crt"

run step ca health