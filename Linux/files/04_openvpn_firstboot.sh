	#!/bin/bash
set -euo pipefail

CREDS_DIR=/root/OpenVPN_creds
VPN_USER=vpnuser
if [[ -f "$CREDS_DIR/info.txt" ]]; then
  exit 0
fi
install -d -m 0700 "$CREDS_DIR"

IMDS=http://169.254.169.254/latest
TOKEN="$(curl -sf -m 5 --retry 5 -X PUT "$IMDS/api/token" -H 'X-aws-ec2-metadata-token-ttl-seconds: 60' || true)"
IP="$(curl -sf -m 5 --retry 5 -H "X-aws-ec2-metadata-token: $TOKEN" "$IMDS/meta-data/public-ipv4" || true)"
if [[ ! "$IP" =~ ^[0-9]+(\.[0-9]+){3}$ ]]; then
  echo "This VM has no public IP, OpenVPN is not configured"
  exit 1
fi

CLIENT_FILEPATH="$CREDS_DIR/$VPN_USER.ovpn" openvpn-install --log /var/log/openvpn-install.log --no-color install \
  --endpoint "$IP" --cipher AES-256-GCM --client "$VPN_USER"
systemctl is-active openvpn-server@server

umask 077
cat > "$CREDS_DIR/info.txt" <<INFO
SERVER=$IP
PORT=1194/udp
VPN_NETWORK=10.8.0.0/24
VPN_USER=$VPN_USER
CLIENT_CONFIG=$CREDS_DIR/$VPN_USER.ovpn
ADD_USER=sudo openvpn-install client add <name>
INFO
ls -la "$CREDS_DIR"
