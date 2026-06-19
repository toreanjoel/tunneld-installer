#!/bin/bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

need_root() { [ "$EUID" -eq 0 ] || { echo "Please run as root (sudo)"; exit 1; }; }
need_root

APP_DIR="/opt/tunneld"
CONFIG_DIR="/etc/tunneld"
LOG_DIR="/var/log/tunneld"
DATA_DIR="/var/lib/tunneld"
RUN_DIR="/var/run/tunneld"

whiptail --title "Uninstall Tunneld (Pre-Alpha)" --yesno \
"Completely remove Tunneld and its pre-alpha files?

This will:
  1) Stop and disable Tunneld
  2) Remove app/config/data/logs
  3) Remove systemd units (tunneld)
  4) Remove dnsmasq/dhcpcd symlinks (if pointing to Tunneld)

Important:
  - This uninstaller NEVER removes system packages installed via apt
    (e.g. dnsmasq, dhcpcd, iptables etc.).
  - If you no longer need those packages, please remove them manually
    with apt (e.g. 'sudo apt-get purge dnsmasq dhcpcd').

This cannot be undone." 24 80

if [ $? -ne 0 ]; then
  echo "Uninstall cancelled."
  exit 0
fi

echo "Stopping services..."
systemctl stop tunneld 2>/dev/null || true
systemctl disable tunneld 2>/dev/null || true

echo "Removing systemd unit files..."
rm -f /etc/systemd/system/tunneld.service
systemctl daemon-reload || true

echo "Restoring system configs..."
if [ -L /etc/dhcpcd.conf ]; then
  target=$(readlink -f /etc/dhcpcd.conf || true)
  if [[ "$target" == "$CONFIG_DIR/dhcpcd.conf" ]]; then
    rm -f /etc/dhcpcd.conf
    echo "Removed symlink /etc/dhcpcd.conf"
  fi
fi

if [ -L /etc/dnsmasq.conf ]; then
  target=$(readlink -f /etc/dnsmasq.conf || true)
  if [[ "$target" == "$CONFIG_DIR/dnsmasq.conf" ]]; then
    rm -f /etc/dnsmasq.conf
    echo "Removed symlink /etc/dnsmasq.conf"
  fi
fi

systemctl restart dhcpcd 2>/dev/null || true
systemctl restart dnsmasq 2>/dev/null || true

echo "Removing nginx tunneld-managed sites..."
# Tunneld manages per-resource configs under sites-available/sites-enabled
# (named tunneld_<id>). Remove any it left behind.
for link in /etc/nginx/sites-enabled/tunneld_*; do
  [ -e "$link" ] || continue
  rm -f "$link"
done
for conf in /etc/nginx/sites-available/tunneld_*; do
  [ -e "$conf" ] || continue
  rm -f "$conf"
done

systemctl reload nginx 2>/dev/null || systemctl restart nginx 2>/dev/null || true

echo "Removing Tunneld directories..."
rm -rf "$APP_DIR" "$CONFIG_DIR" "$DATA_DIR" "$LOG_DIR" "$RUN_DIR"

# Remove installer backup if present
if [ -d "/var/lib/tunneld/backup" ]; then
  rm -rf "/var/lib/tunneld/backup"
  echo "Removed installer backup"
fi

# Clean up dnsmasq drop-ins Tunneld created
rm -f /etc/dnsmasq.d/tunneld_dns.conf /etc/dnsmasq.d/tunneld_resources.conf 2>/dev/null || true

systemctl daemon-reload || true

whiptail --title "Uninstall Complete" --msgbox \
"Tunneld (pre-alpha) has been removed.

Removed:
  - $APP_DIR
  - $CONFIG_DIR
  - $DATA_DIR
  - $LOG_DIR
  - $RUN_DIR
  - systemd unit (tunneld.service)
  - dnsmasq drop-ins (tunneld_dns.conf, tunneld_resources.conf)
  - nginx tunneld_* site configs

Left untouched unless they pointed to Tunneld:
  - /etc/dnsmasq.conf
  - /etc/dhcpcd.conf

Note:
  - nginx remains installed; default site stays disabled unless you re-enable it.
  - System packages installed as dependencies (dnsmasq, dhcpcd, iptables etc.) were NOT removed.
  - The Tunneld uninstaller never removes OS packages.
    If you want to remove them, use e.g.:
      sudo apt-get purge dnsmasq dhcpcd nginx iptables

Base services (dhcpcd, dnsmasq) were restarted.
" 24 84

echo "Tunneld uninstall complete."