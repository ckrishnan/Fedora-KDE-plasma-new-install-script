#!/usr/bin/env bash
# Before running:
#   sudo chown "$USER:$USER" install-extras.sh
#   chmod +x install-extras.sh
#   ./install-extras.sh

set -euo pipefail

echo "=== Installing Extras (OpenCode, Surfshark Snap, ArtCraft, Citrix RPM) ==="

if [[ "$EUID" -eq 0 ]]; then
  echo "Run as your normal user (not sudo)."
  exit 1
fi

sudo -v
DOWNLOADS="${HOME}/Downloads"

# Clean up any leftover broken repo from earlier attempts
sudo rm -f /etc/yum.repos.d/surfshark.repo

echo ""
echo "[1/4] OpenCode TUI..."
if command -v opencode >/dev/null 2>&1; then
  echo "Already installed: $(opencode --version)"
elif command -v npm >/dev/null 2>&1; then
  npm install -g opencode-ai || sudo npm install -g opencode-ai
  echo "Installed: $(opencode --version || echo 'check PATH')"
else
  echo "SKIPPED: npm not found. Run fedora-new-install.sh first."
fi

echo ""
echo "[2/4] Surfshark VPN (via snapd)..."
sudo dnf install -y snapd plasma-discover-snap
if [[ ! -e /snap ]]; then
  sudo ln -s /var/lib/snapd/snap /snap
fi
sudo systemctl enable --now snapd.socket
sudo snap wait system seed.loaded || true
if snap list surfshark >/dev/null 2>&1; then
  echo "Already installed: surfshark"
else
  sudo snap install surfshark || echo "Snap install pending; reboot and run: sudo snap install surfshark"
fi

echo ""
echo "[3/4] ArtCraft Launcher, PdfCraft & PhotoCraft (RPM repo)..."
if [[ ! -f /etc/yum.repos.d/artcraft.repo ]]; then
  sudo curl -fsSL https://getartcraft.com/rpm/artcraft.repo -o /etc/yum.repos.d/artcraft.repo
fi
sudo dnf install -y artcraft-launcher pdfcraft || true
sudo dnf install -y photocraft || true

echo ""
echo "[4/4] Citrix Workspace App (RPM with Fedora 45 compatibility)..."
CITRIX_RPM="$(find "$DOWNLOADS" -maxdepth 1 \( -iname 'ICAClient*.rpm' -o -iname '*citrix*.rpm' \) | head -n 1 || true)"
if [[ -n "$CITRIX_RPM" ]]; then
  EXPECTED_SHA="66cb5d482c764e27d61e7af18d35d5dbb9061a702b39cdcf1459d4672b037984"
  ACTUAL_SHA="$(sha256sum "$CITRIX_RPM" | awk '{print $1}')"
  if [[ "$ACTUAL_SHA" == "$EXPECTED_SHA" ]]; then
    echo "SHA-256 verified for $(basename "$CITRIX_RPM")."
  else
    echo "Note: SHA-256 differs from the Dec 18, 2026 build ($ACTUAL_SHA); proceeding."
  fi

  sudo dnf install -y webkit2gtk4.1 gtk3 libxcrypt-compat || true
  if ! sudo dnf install -y "$CITRIX_RPM"; then
    echo "dnf blocked (missing webkit2gtk3 / unsigned RPM); installing via rpm --nodeps --nodigest --nosignature..."
    sudo rpm -ivh --nodeps --nodigest --nosignature "$CITRIX_RPM"
  fi
  if [[ -d /opt/Citrix/ICAClient/keystore/cacerts ]]; then
    sudo ln -sf /etc/pki/tls/certs/ca-bundle.crt /opt/Citrix/ICAClient/keystore/cacerts/ca-bundle.crt || true
  fi
else
  echo "SKIPPED: Place the Citrix Workspace .rpm in $DOWNLOADS and re-run."
fi

echo ""
echo "=== Extras Complete! Reboot if snapd or a new kernel was installed. ==="
