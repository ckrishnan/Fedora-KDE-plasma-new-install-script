#!/usr/bin/env bash
# Before running this script on a fresh install:
#   sudo chown "$USER:$USER" fedora-new-install.sh
#   chmod +x fedora-new-install.sh
#   ./fedora-new-install.sh

set -euo pipefail

echo "=== Fedora KDE Plasma Post-Install Setup (Dell XPS 13 / 8GB RAM) ==="

if [[ "$EUID" -eq 0 ]]; then
  echo "Please run this script as your normal user (not sudo). It will prompt for sudo when needed."
  exit 1
fi

TARGET_USER="${SUDO_USER:-$USER}"
TARGET_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"

sudo -v

echo ""
echo "[0/8] Refreshing metadata and upgrading existing system packages..."
KERNEL_BEFORE="$(rpm -q kernel)"
sudo dnf upgrade --refresh -y
KERNEL_AFTER="$(rpm -q kernel)"

if [[ "$KERNEL_BEFORE" != "$KERNEL_AFTER" ]]; then
  echo "Notice: A new kernel was installed ($KERNEL_AFTER). Reboot after setup finishes."
fi

echo ""
echo "[1/8] Safely removing redundant apps (keeping LibreOffice & Okular)..."
CANDIDATE_REMOVE=(
  kmail korganizer kaddressbook kontact akregator kmail-account-wizard
  firefox gwenview elisa-player dragon kolourpaint kdeconnect-kde
)

TO_REMOVE=()
for pkg in "${CANDIDATE_REMOVE[@]}"; do
  if rpm -q "$pkg" >/dev/null 2>&1; then
    TO_REMOVE+=("$pkg")
  fi
done

PROTECTED_PATTERN='^(plasma-desktop|plasma-workspace|kde-plasma|sddm|systemd|libreoffice|okular|dnf5?)'

if ((${#TO_REMOVE[@]} > 0)); then
  DRY_RUN_OUT="$(dnf remove --setopt=tsflags=test -y "${TO_REMOVE[@]}" 2>&1 || true)"
  if grep -E "(^| )(Removing|Erasing):.*(${PROTECTED_PATTERN})" <<<"$DRY_RUN_OUT" >/dev/null 2>&1; then
    echo "SAFETY ABORT: dnf dry-run matched a protected package. Skipping removal."
  else
    sudo dnf remove -y "${TO_REMOVE[@]}"
  fi
else
  echo "No matching redundant packages found to remove."
fi

for keep_pkg in libreoffice-core okular; do
  rpm -q "$keep_pkg" >/dev/null 2>&1 && echo "Verified kept: $keep_pkg" || true
done

echo ""
echo "[2/8] Disabling and purging Baloo file indexing..."
if command -v balooctl6 >/dev/null 2>&1; then
  balooctl6 disable || true
  balooctl6 purge || true
fi

echo ""
echo "[3/8] Enabling RPM Fusion, ArtCraft, Google Chrome, and VS Code repositories..."
FEDORA_VER="$(rpm -E %fedora)"

sudo dnf install -y \
  "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-${FEDORA_VER}.noarch.rpm" \
  "https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-${FEDORA_VER}.noarch.rpm"

sudo curl -fsSL https://getartcraft.com/rpm/artcraft.repo -o /etc/yum.repos.d/artcraft.repo

sudo tee /etc/yum.repos.d/google-chrome.repo >/dev/null << 'EOF'
[google-chrome]
name=google-chrome
baseurl=https://dl.google.com/linux/chrome/rpm/stable/x86_64
enabled=1
gpgcheck=1
gpgkey=https://dl.google.com/linux/linux_signing_key.pub
EOF

sudo rpm --import https://packages.microsoft.com/keys/microsoft.asc
sudo tee /etc/yum.repos.d/vscode.repo >/dev/null << 'EOF'
[code]
name=Visual Studio Code
baseurl=https://packages.microsoft.com/yumrepos/vscode
enabled=1
gpgcheck=1
gpgkey=https://packages.microsoft.com/keys/microsoft.asc
EOF

echo ""
echo "[4/8] Installing core apps, dev stack, ArtCraft, and Intel VA-API video codecs..."
sudo dnf install -y \
  google-chrome-stable code \
  nodejs mariadb-server mariadb \
  git curl jq htop btop \
  intel-media-driver libva-utils \
  artcraft-launcher pdfcraft

sudo dnf install -y photocraft || true

echo ""
echo "[5/8] Keeping MariaDB disabled at boot (start on demand)..."
sudo systemctl disable --now mariadb || true

echo ""
echo "[6/8] Tuning ZRAM and kernel VM parameters for snappy 8GB multitasking..."
sudo tee /etc/sysctl.d/99-xps-zram-tune.conf >/dev/null << 'EOF'
vm.swappiness = 150
vm.page-cluster = 0
vm.vfs_cache_pressure = 50
EOF
sudo sysctl --system >/dev/null

echo ""
echo "[7/8] Disabling KDE Discover background autostart..."
mkdir -p "${TARGET_HOME}/.config/autostart"
cat > "${TARGET_HOME}/.config/autostart/org.kde.discover.notifier.desktop" << 'EOF'
[Desktop Entry]
Hidden=true
EOF
chown -R "$TARGET_USER:$TARGET_USER" "${TARGET_HOME}/.config/autostart"

echo ""
echo "[8/8] Speeding up KDE Plasma animations..."
if command -v kwriteconfig6 >/dev/null 2>&1; then
  kwriteconfig6 --file kdeglobals --group KDE --key AnimationDurationFactor 0.5
fi

echo ""
echo "=== Base Setup Complete! Run install-extras.sh next, then reboot. ==="
