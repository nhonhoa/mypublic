#!/bin/bash
# ChultraView - dua Raspberry Pi vao VPN trung tam. Khong chua bi mat: Pi TU SINH khoa rieng.
# Ban public: https://github.com/nhonhoa/mypublic/tree/main/chultraview  (huong dan trong README.md o do)
#
#   curl -fsSL https://raw.githubusercontent.com/nhonhoa/mypublic/main/chultraview/pi-install.sh | sudo bash
#
# Script hoi TEN MAY (Enter = hostname). IP tu tinh tu khoa cua Pi, khong can go so.
# Tuy chon (sau `bash -s`):  "<ten may>"  [user-ssh]  [--new-key]
#   [user-ssh] user ma trung tam se SSH vao (mac dinh: user goi sudo)
#   --new-key  bo khoa cu, sinh khoa moi (IP cung doi; phai dang ky lai)
#
# Pi nay nhan SSH/VNC tu trung tam (10.10.0.1) VA tu cac MAY VAN HANH (10.10.255.0/24, SSH bang chung chi CA cua trung tam).
# Chay lai an toan: giu nguyen khoa (va IP). Cuoi cung in MA DANG KY de dan vao ChultraView.
set -euo pipefail

# >>> hub: tu sinh bang `python -m vpn.hub export` - khong sua tay
CHV_HUB_PUBLIC_KEY="${CHV_HUB_PUBLIC_KEY:-jjif+h893nkg8YRwz2Txn+O2Yy2CM7nZ+6Iyk/GdmwE=}"
CHV_ENDPOINT="${CHV_ENDPOINT:-chviet.ddns.net}"
CHV_PORT="${CHV_PORT:-51820}"
CHV_HUB_IP="${CHV_HUB_IP:-10.10.0.1}"
CHV_HUB_SSH_PUBKEY="${CHV_HUB_SSH_PUBKEY:-ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJ5RCD/9YbVhOtJNf0gzJnvq+2ngh/QyFS1lpDYBAbSS chultraview-hub}"
CHV_SSH_CA_PUBKEY="${CHV_SSH_CA_PUBKEY:-ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDCV8/DzefxcU5nPPez7smj37CtluCYkj27s/SgxlwYF chultraview-ca}"
# <<< hub

# Toan bo nam trong main(): khi chay kieu `curl | bash`, bash doc het script truoc khi chay.
main() {
[ "$(id -u)" = 0 ] || { echo "Hay chay bang sudo"; exit 1; }

local NEW_KEY=0 ARGS=() a
for a in "$@"; do
  case "$a" in
    --new-key) NEW_KEY=1 ;;
    *) ARGS+=("$a") ;;
  esac
done
set -- "${ARGS[@]+"${ARGS[@]}"}"

local NAME="${CHV_NAME:-${1:-}}" DEF_NAME
DEF_NAME="$( [ -f /etc/chv-device ] && . /etc/chv-device && printf '%s' "$CHV_SAVED_NAME" || hostname)"
if [ -z "$NAME" ] && [ -r /dev/tty ]; then
  read -r -p "Ten may (vd: CH Quan 1 - quay thu ngan) [Enter = $DEF_NAME]: " NAME </dev/tty || true
fi
NAME="$(printf '%s' "${NAME:-$DEF_NAME}" | tr -d '\r\n' | cut -c1-80)"
local USR="${CHV_SSH_USER:-${2:-${SUDO_USER:-pi}}}"
[ "$USR" != root ] || { echo "Hay chay 'sudo' tu user thuong (vd pi), hoac ghi user: ... | sudo bash -s \"$NAME\" pi"; exit 1; }
id "$USR" >/dev/null 2>&1 || { echo "Khong co user '$USR' tren may nay"; exit 1; }
local HOME_DIR
HOME_DIR="$(getent passwd "$USR" | cut -d: -f6)"

echo "[1/5] Cai goi..."
apt-get update -qq </dev/null
DEBIAN_FRONTEND=noninteractive apt-get install -y -qq wireguard-tools nftables openssh-server </dev/null >/dev/null

install -d -m 700 /etc/wireguard
umask 077
if [ -n "${CHV_PRIVATE_KEY:-}" ]; then
  printf '%s\n' "$CHV_PRIVATE_KEY" > /etc/wireguard/chv.key
elif [ "$NEW_KEY" = 1 ] || [ ! -s /etc/wireguard/chv.key ]; then
  wg genkey > /etc/wireguard/chv.key
fi
local PRIV PUB
PRIV="$(cat /etc/wireguard/chv.key)"
PUB="$(printf '%s\n' "$PRIV" | wg pubkey)"
if [ -z "${CHV_VPN_IP:-}" ] && [ -f /etc/wireguard/chv.conf ] \
   && grep -qxF "PrivateKey = $PRIV" /etc/wireguard/chv.conf; then
  # Chay lai voi CUNG khoa: giu IP dang dung (vd 10.10.0.x do lenh mot dong cua server cap), khong tinh lai tu khoa
  CHV_VPN_IP="$(sed -n 's#^Address = \(10\.10\.[0-9]*\.[0-9]*\)/32$#\1#p' /etc/wireguard/chv.conf | head -n1)"
fi
if [ -z "${CHV_VPN_IP:-}" ]; then
  # IP = ham bam cua khoa cong khai (server tinh GIONG HET: vpn/hub.py ip_from_pubkey)
  local H
  H="$(printf '%s' "$PUB" | sha256sum | cut -c1-4)"
  CHV_VPN_IP="10.10.$(( 16#${H:0:2} % 254 + 1 )).$(( 16#${H:2:2} % 254 + 1 ))"
fi
echo "[2/5] Cau hinh WireGuard (chv) = $CHV_VPN_IP..."
cat > /etc/wireguard/chv.conf <<WGEOF
[Interface]
PrivateKey = $PRIV
Address = $CHV_VPN_IP/32

[Peer]
PublicKey = $CHV_HUB_PUBLIC_KEY
Endpoint = $CHV_ENDPOINT:$CHV_PORT
AllowedIPs = $CHV_HUB_IP/32, 10.10.255.0/24
PersistentKeepalive = 25
WGEOF
umask 022
unset PRIV CHV_PRIVATE_KEY
systemctl enable wg-quick@chv >/dev/null 2>&1
systemctl restart wg-quick@chv

# IP nha mang cua trung tam co the doi (DDNS): phan giai lai moi 5 phut
cat > /usr/local/sbin/chv-reresolve <<EOF
#!/bin/sh
wg set chv peer $CHV_HUB_PUBLIC_KEY endpoint $CHV_ENDPOINT:$CHV_PORT 2>/dev/null || true
EOF
chmod 755 /usr/local/sbin/chv-reresolve
cat > /etc/systemd/system/chv-reresolve.service <<'EOF'
[Unit]
Description=ChultraView re-resolve VPN endpoint
After=network-online.target wg-quick@chv.service
[Service]
Type=oneshot
ExecStart=/usr/local/sbin/chv-reresolve
EOF
cat > /etc/systemd/system/chv-reresolve.timer <<'EOF'
[Unit]
Description=ChultraView re-resolve VPN endpoint every 5 min
[Timer]
OnBootSec=2min
OnUnitActiveSec=5min
[Install]
WantedBy=timers.target
EOF

echo "[3/5] SSH key cua trung tam cho user $USR..."
install -d -m 700 -o "$USR" -g "$USR" "$HOME_DIR/.ssh"
touch "$HOME_DIR/.ssh/authorized_keys"
grep -qF "$CHV_HUB_SSH_PUBKEY" "$HOME_DIR/.ssh/authorized_keys" || echo "$CHV_HUB_SSH_PUBKEY" >> "$HOME_DIR/.ssh/authorized_keys"
chown "$USR:$USR" "$HOME_DIR/.ssh/authorized_keys"; chmod 600 "$HOME_DIR/.ssh/authorized_keys"
# Tin CA SSH cua trung tam: may van hanh dang nhap bang chung chi ngan han do CA ky (chv-unlock khong go muc nay)
if [ -n "${CHV_SSH_CA_PUBKEY:-}" ]; then
  printf '%s\n' "$CHV_SSH_CA_PUBKEY" > /etc/ssh/chv_user_ca.pub
  chmod 644 /etc/ssh/chv_user_ca.pub
  install -d -m 755 /etc/ssh/sshd_config.d
  printf 'TrustedUserCAKeys /etc/ssh/chv_user_ca.pub\n' > /etc/ssh/sshd_config.d/05-chv-ca.conf
  # sshd_config phai include sshd_config.d (neu thieu thi them len dau file)
  if ! grep -qE '^[[:space:]]*Include[[:space:]]+/etc/ssh/sshd_config\.d/\*\.conf' /etc/ssh/sshd_config; then
    sed -i '1i Include /etc/ssh/sshd_config.d/*.conf' /etc/ssh/sshd_config
  fi
else
  echo "  [CANH BAO] CHV_SSH_CA_PUBKEY rong - bo qua cau hinh CA (may van hanh chua SSH duoc)"
fi
systemctl enable --now ssh >/dev/null 2>&1 || true
systemctl reload ssh >/dev/null 2>&1 || true

echo "[4/5] VNC..."
if command -v raspi-config >/dev/null; then raspi-config nonint do_vnc 0 </dev/null || echo "  (khong bat duoc VNC - bo qua)"; fi

echo "[5/5] Cai lenh chv-lockdown / chv-unlock..."
cat > /etc/chv-fw.nft <<EOF
table inet chv
delete table inet chv
table inet chv {
  chain input {
    type filter hook input priority -10; policy accept;
    iifname "lo" accept
    iifname "chv" ip saddr { $CHV_HUB_IP, 10.10.255.0/24 } tcp dport { 22, 5900 } accept
    tcp dport { 22, 5900 } drop
  }
}
EOF
cat > /etc/systemd/system/chv-fw.service <<'EOF'
[Unit]
Description=ChultraView: SSH/VNC chi nhan ket noi tu trung tam + may van hanh qua VPN
After=network-pre.target
[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/sbin/nft -f /etc/chv-fw.nft
ExecStop=/usr/sbin/nft delete table inet chv
[Install]
WantedBy=multi-user.target
EOF
cat > /usr/local/sbin/chv-lockdown <<EOF
#!/bin/bash
# Chi chay SAU KHI da SSH thanh cong tu trung tam qua VPN.
set -e
printf 'PasswordAuthentication no\nKbdInteractiveAuthentication no\nPermitRootLogin no\n' > /etc/ssh/sshd_config.d/10-chultraview.conf
systemctl reload ssh
systemctl enable --now chv-fw.service
echo "Da khoa: SSH chi dung key, SSH/VNC chi nhan tu $CHV_HUB_IP va may van hanh (10.10.255.0/24) qua VPN."
EOF
cat > /usr/local/sbin/chv-unlock <<'EOF'
#!/bin/bash
set -e
rm -f /etc/ssh/sshd_config.d/10-chultraview.conf
systemctl reload ssh
systemctl disable --now chv-fw.service || true
echo "Da go khoa SSH/VNC."
EOF
chmod 755 /usr/local/sbin/chv-lockdown /usr/local/sbin/chv-unlock
systemctl daemon-reload
systemctl enable --now chv-reresolve.timer >/dev/null 2>&1

printf 'CHV_SAVED_NAME=%q\nCHV_SAVED_USER=%q\n' "$NAME" "$USR" > /etc/chv-device
cat > /usr/local/sbin/chv-code <<'EOF'
#!/bin/bash
# In lai ma dang ky ChultraView cua may nay
. /etc/chv-device
echo "chv1:$(wg pubkey < /etc/wireguard/chv.key):$CHV_SAVED_USER:$CHV_SAVED_NAME"
EOF
chmod 755 /usr/local/sbin/chv-code

echo
echo "XONG: $NAME = $CHV_VPN_IP, user SSH: $USR"
echo "================================================================"
echo " MA DANG KY - gui cho trung tam (dan vao ChultraView > Thiet bi VPN):"
echo
echo "chv1:$PUB:$USR:$NAME"
echo
echo "================================================================"
echo "VPN se len khi trung tam bam 'Mo'. Sau lan SSH dau tien thanh cong, chay: sudo chv-lockdown"
echo "Xem lai ma nay bat cu luc nao: sudo chv-code"
}

main "$@"
