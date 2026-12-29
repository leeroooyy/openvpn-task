#!/bin/bash
set -euo pipefail

COMMIT=b330a02a1a3004a40698a9f3f98305e2b56dc75b
SHA256=fefcdeea7277aa94826283ba6af6954c8ae7186ab96838e74fd445f4b88f14af
DEST=/usr/local/sbin/openvpn-install

curl --proto '=https' -fsSL --retry 5 \
  "https://raw.githubusercontent.com/angristan/openvpn-install/${COMMIT}/openvpn-install.sh" -o "$DEST"
echo "$SHA256  $DEST" | sha256sum -c -
chown root:root "$DEST"
chmod 0755 "$DEST"
ln -sf "$DEST" /usr/sbin/openvpn-install
openvpn-install --help
