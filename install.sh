#!/bin/bash
# Install the Omarchy side. Does not touch the keyboard.
#   ./install.sh          color tool, theme hook and login service (no root)
#   ./install.sh --udev   also the udev rule that lets them reach the keyboard
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

install -Dm755 host/drop-ctrl-theme "$HOME/.local/bin/drop-ctrl-theme"
install -Dm644 host/drop-ctrl-theme.service "$HOME/.config/systemd/user/drop-ctrl-theme.service"
systemctl --user daemon-reload
omarchy-hook-install theme-set host/30-drop-ctrl

if [[ ${1:-} == --udev ]]; then
  sudo install -m644 host/70-drop-ctrl.rules /etc/udev/rules.d/70-drop-ctrl.rules
  sudo udevadm control --reload
  sudo udevadm trigger --subsystem-match=hidraw --action=change
  echo "Installed /etc/udev/rules.d/70-drop-ctrl.rules"
fi
