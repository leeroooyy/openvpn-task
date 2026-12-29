#!/bin/bash
set -euo pipefail

. /etc/os-release
echo "OS: $ID $VERSION_ID"

case "$ID" in
  debian|ubuntu)
    export DEBIAN_FRONTEND=noninteractive
    APT="apt-get -y -o DPkg::Lock::Timeout=600 -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold"
    for i in 1 2 3 4 5; do
      if $APT update && $APT full-upgrade && $APT install ca-certificates curl iproute2 iputils-ping; then break; fi
      if [[ "$i" -eq 5 ]]; then echo "apt failed 5 times"; exit 1; fi
      echo "apt failed (mirror sync?), retry $i/5 in 60s"
      sleep 60
    done
    ;;

  fedora|rocky|almalinux|rhel)
    dnf -y upgrade
    command -v curl >/dev/null || dnf -y install curl
    dnf -y install ca-certificates iproute iputils
    if [[ "$ID" == rhel ]]; then
      dnf -y install "https://dl.fedoraproject.org/pub/epel/epel-release-latest-${VERSION_ID%%.*}.noarch.rpm" dnf-plugins-core
      dnf copr enable -y @OpenVPN/openvpn-release-2.7 "epel-${VERSION_ID%%.*}-x86_64" \
        || echo "Copr is not available, OpenVPN will be installed from EPEL"
    fi
    ;;

  sles)
    for i in $(seq 1 60); do
      zypper --non-interactive lr >/dev/null 2>&1 && break
      echo "Waiting for SUSE repositories... ($i/60)"
      sleep 10
    done
    zypper --non-interactive --gpg-auto-import-keys refresh
    zypper --non-interactive update
    zypper --non-interactive install openvpn iptables openssl ca-certificates curl tar bind-utils socat iproute2 iputils
    ;;

  *)
    echo "Unsupported OS: $ID"
    exit 1
    ;;
esac
