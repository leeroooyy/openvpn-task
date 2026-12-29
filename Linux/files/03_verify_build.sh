#!/bin/bash
set -euo pipefail

WORK=/tmp/openvpn-build
SERVICE=openvpn-server@server
TEST_USER=buildtest
NS=vpntest
LOG=/tmp/openvpn-build/install.log
CLIENT_PID=""
mkdir -p "$WORK"

start_client() { 
  ip netns exec "$NS" openvpn --config "$WORK/client.ovpn" --pull-filter ignore dhcp-option >"$1" 2>&1 &
  CLIENT_PID=$!
}
stop_client() {
  kill "$CLIENT_PID" 2>/dev/null || true
  wait "$CLIENT_PID" 2>/dev/null || true
}
fail() {
  echo "ERROR: $1"
  echo "--- client log ---"
  cat "$WORK"/client*.log 2>/dev/null || true
  echo "--- server log ---"
  journalctl -u "$SERVICE" -n 60 --no-pager || true
  echo "--- install log ---"
  tail -n 60 "$LOG" || true
  exit 1
}

CLIENT_FILEPATH="$WORK/client.ovpn" openvpn-install --log "$LOG" --no-color install \
  --endpoint 10.99.0.1 --cipher AES-256-GCM --client "$TEST_USER" || fail "openvpn-install failed"
systemctl is-active "$SERVICE" || fail "service is not active"
systemctl is-enabled "$SERVICE"
OPENVPN_VERSION="$( (openvpn --version || true) | awk 'NR == 1 { print $2 }')"

ip netns add "$NS"
ip link add veth-srv type veth peer name veth-cli
ip link set veth-cli netns "$NS"
ip addr add 10.99.0.1/24 dev veth-srv
ip link set veth-srv up
ip netns exec "$NS" ip addr add 10.99.0.2/24 dev veth-cli
ip netns exec "$NS" ip link set lo up
ip netns exec "$NS" ip link set veth-cli up
ip netns exec "$NS" ip route add default via 10.99.0.1

start_client "$WORK/client1.log"
for i in $(seq 1 30); do
  if grep -q 'Initialization Sequence Completed' "$WORK/client1.log"; then break; fi
  if [[ "$i" -eq 30 ]]; then fail "client did not connect"; fi
  sleep 1
done
echo "Client connected: ok"
if grep -iE 'error|warning|deprecated|failed|cannot' "$WORK/client1.log"; then fail "client log is not clean"; fi
echo "Client log without errors and warnings: ok"

ip netns exec "$NS" ping -c 3 -W 3 10.8.0.1 || fail "VPN server 10.8.0.1 is not reachable"
CODE="$(ip netns exec "$NS" curl -s -o /dev/null -w '%{http_code}' --retry 3 --max-time 15 https://1.1.1.1/ || true)"
echo "Internet through VPN: HTTP $CODE"
[[ "$CODE" =~ ^[23] ]] || fail "no internet through VPN (NAT)"
stop_client

openvpn-install --log "$LOG" --no-color client revoke "$TEST_USER" --force || fail "revoke failed"
start_client "$WORK/client2.log"
sleep 15
if grep -q 'Initialization Sequence Completed' "$WORK/client2.log"; then fail "revoked user can still connect"; fi
stop_client
echo "Revoked user refused: ok"

ip netns del "$NS"
ip link del veth-srv 2>/dev/null || true
openvpn-install --log "$LOG" --no-color uninstall --force
[[ ! -e /etc/openvpn/server/server.conf ]] || fail "server.conf is still in the image"
[[ -z "$(find /etc/openvpn -name '*.key' 2>/dev/null)" ]] || fail "private keys are still in the image"

echo "BUILD_SUMMARY openvpn=$OPENVPN_VERSION"
