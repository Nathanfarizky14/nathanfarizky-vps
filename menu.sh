#!/bin/bash
# NATHANFARIZKY VPN PREMIUM - Menu
# Lifetime, tanpa exp/lisensi/whitelist.
BASE=/etc/nathanfarizky
DB=$BASE/accounts.txt
XCONF=/etc/xray/config.json
DOMAIN=$(cat "$BASE/domain" 2>/dev/null || hostname)
NSDOMAIN=$(cat "$BASE/nsdomain" 2>/dev/null || echo "ns.$DOMAIN")
mkdir -p "$BASE"; touch "$DB"

svc() { [ "$(systemctl is-active "$1" 2>/dev/null)" = "active" ] && echo "ON " || echo "OFF"; }
count() { grep -c "^$1|" "$DB" 2>/dev/null || true; }

banner() {
  clear
  local ram cpu
  ram=$(free -m | awk '/Mem:/{print $3"/"$2" MB"}')
  cpu=$(nproc)
  echo "╔══════════════════════════════════════════════╗"
  echo "║        NATHANFARIZKY VPN PREMIUM             ║"
  echo "║        Lifetime - Tanpa Masa Aktif           ║"
  echo "╚══════════════════════════════════════════════╝"
  echo " Domain     : $DOMAIN"
  echo " NS Domain  : $NSDOMAIN"
  echo " SlowDNS    : $(svc slowdns)"
  echo " RAM        : $ram   CPU: $cpu Core"
  echo " Tanggal    : $(date '+%d-%m-%Y %H:%M') WIB"
  echo "────────────────────────────────────────────────"
  echo " Akun SSH/OVPN : $(count ssh)   VMess: $(count vmess)   VLESS: $(count vless)"
  echo " Trojan/gRPC   : $(count trojan)   Shadowsocks: $(count ss)"
  echo "────────────────────────────────────────────────"
  echo " SSH: $(svc ssh) NGINX: $(svc nginx) XRAY: $(svc xray) WS-ePRO: $(svc sshws)"
  echo " DROPBEAR: $(svc dropbear) HAPROXY: $(svc haproxy) SLOWDNS: $(svc slowdns)"
  echo " STUNNEL: $(svc stunnel4) BADVPN: $(svc badvpn@7100)"
  echo "────────────────────────────────────────────────"
}

# --- edit config xray: $1=aksi add/del $2=proto $3=user $4=secret ---
xray_edit() {
  python3 - "$1" "$2" "$3" "$4" "$XCONF" <<'PY'
import json, sys
aksi, proto, user, secret, path = sys.argv[1:6]
tags = {f"{proto}-ws", f"{proto}-grpc"}
with open(path) as f: cfg = json.load(f)
for ib in cfg["inbounds"]:
    if ib.get("tag") not in tags: continue
    clients = ib["settings"].setdefault("clients", [])
    clients[:] = [c for c in clients if c.get("email") != user]
    if aksi == "add":
        if proto in ("vmess", "vless"):
            clients.append({"id": secret, "email": user, "level": 0})
        elif proto == "trojan":
            clients.append({"password": secret, "email": user, "level": 0})
        elif proto == "ss":
            clients.append({"method": "aes-128-gcm", "password": secret, "email": user, "level": 0})
with open(path, "w") as f: json.dump(cfg, f, indent=2)
PY
  systemctl restart xray
}

print_xray() { # proto user secret days
  local proto=$1 user=$2 secret=$3 days=$4 exp path link
  exp=$(date -d "+$days days" '+%d-%m-%Y')
  case $proto in
    vmess) path=/vmess
      link="vmess://$(printf '{"v":"2","ps":"%s","add":"%s","port":"443","id":"%s","aid":"0","net":"ws","path":"/vmess","host":"%s","tls":"tls","sni":"%s"}' "$user" "$DOMAIN" "$secret" "$DOMAIN" "$DOMAIN" | base64 -w0)";;
    vless) path=/vless
      link="vless://$secret@$DOMAIN:443?encryption=none&security=tls&sni=$DOMAIN&type=ws&host=$DOMAIN&path=%2Fvless#$user";;
    trojan) path=/trojan-ws
      link="trojan://$secret@$DOMAIN:443?security=tls&sni=$DOMAIN&type=ws&host=$DOMAIN&path=%2Ftrojan-ws#$user";;
    ss) path=/ss-ws
      link="ss://$(printf 'aes-128-gcm:%s' "$secret" | base64 -w0)@$DOMAIN:443?plugin=v2ray-plugin%3Btls%3Bhost%3D$DOMAIN%3Bpath%3D%2Fss-ws#$user";;
  esac
  echo "══════════ AKUN ${proto^^} ══════════"
  echo " Username : $user"
  echo " Server   : $DOMAIN"
  echo " Port TLS : 443   Port non-TLS: 80"
  echo " Path WS  : $path"
  echo " gRPC     : ${proto}-grpc"
  echo " SNI/Host : $DOMAIN"
  echo " UUID/Pass: $secret"
  echo " Exp akun : $exp ($days hari)"
  echo " Link     : $link"
  echo "══════════════════════════════════"
}

add_xray() { # proto
  local proto=$1 user days secret
  read -rp "Username: " user; [ -z "$user" ] && return
  if grep -q "^$proto|$user|" "$DB"; then echo "User sudah ada."; return; fi
  read -rp "Masa aktif akun (hari) [30]: " days; days=${days:-30}
  if [ "$proto" = vmess ] || [ "$proto" = vless ]; then
    secret=$(cat /proc/sys/kernel/random/uuid)
  else
    secret=$(openssl rand -hex 8)
  fi
  xray_edit add "$proto" "$user" "$secret"
  echo "$proto|$user|$secret|$(date -d "+$days days" '+%Y-%m-%d')" >> "$DB"
  print_xray "$proto" "$user" "$secret" "$days"
}

del_xray() {
  local proto=$1 user
  grep "^$proto|" "$DB" | cut -d'|' -f2,4
  read -rp "Username yang dihapus: " user; [ -z "$user" ] && return
  xray_edit del "$proto" "$user" ""
  sed -i "/^$proto|$user|/d" "$DB"
  echo "Akun $user dihapus."
}

list_xray() { echo "--- Akun $1 (user | exp) ---"; grep "^$1|" "$DB" | cut -d'|' -f2,4; }

add_ssh() {
  local user pass days
  read -rp "Username: " user; [ -z "$user" ] && return
  read -rp "Password: " pass; [ -z "$pass" ] && return
  read -rp "Masa aktif akun (hari) [30]: " days; days=${days:-30}
  id "$user" >/dev/null 2>&1 || useradd -M -s /bin/false "$user"
  echo "$user:$pass" | chpasswd
  chage -E "$(date -d "+$days days" '+%Y-%m-%d')" "$user" 2>/dev/null || true
  sed -i "/^ssh|$user|/d" "$DB"
  echo "ssh|$user|-|$(date -d "+$days days" '+%Y-%m-%d')" >> "$DB"
  echo "══════════ AKUN SSH ══════════"
  echo " Username : $user"
  echo " Password : $pass"
  echo " Server   : $DOMAIN"
  echo " Port SSH : 22   Dropbear: 109/143   SSH-WS: 8880"
  echo " Exp akun : $(date -d "+$days days" '+%d-%m-%Y')"
  echo "══════════════════════════════"
}
del_ssh() {
  grep "^ssh|" "$DB" | cut -d'|' -f2,4
  local user; read -rp "Username yang dihapus: " user; [ -z "$user" ] && return
  userdel "$user" 2>/dev/null || true
  sed -i "/^ssh|$user|/d" "$DB"; echo "Akun $user dihapus."
}

submenu() { # judul proto
  while true; do
    banner
    echo "  $1"
    echo "  1. Tambah Akun"
    echo "  2. Hapus Akun"
    echo "  3. List Akun"
    echo "  0. Kembali"
    read -rp " Pilih: " c
    case $c in
      1) if [ "$2" = ssh ]; then add_ssh; else add_xray "$2"; fi;;
      2) if [ "$2" = ssh ]; then del_ssh; else del_xray "$2"; fi;;
      3) if [ "$2" = ssh ]; then grep "^ssh|" "$DB" | cut -d'|' -f2,4; else list_xray "$2"; fi;;
      0) return;;
      *) echo "Pilihan salah.";;
    esac
    read -rp "Enter untuk lanjut..." _
  done
}

trial() {
  local user="trial$(openssl rand -hex 3)" secret
  secret=$(openssl rand -hex 8)
  xray_edit add trojan "$user" "$secret"
  echo "trojan|$user|$secret|$(date -d '+1 day' '+%Y-%m-%d')" >> "$DB"
  echo "Akun trial Trojan 1 hari:"
  print_xray trojan "$user" "$secret" 1
}

speedtest() {
  if command -v speedtest-cli >/dev/null; then speedtest-cli --simple
  elif command -v speedtest >/dev/null; then speedtest
  else echo "speedtest-cli belum terpasang. Install: apt-get install -y speedtest-cli"
       ping -c 4 8.8.8.8; fi
}

arch_info() {
  echo "  ARSITEKTUR MODERN (tanpa sslh)"
  echo "  443 -> HAProxy (baca SNI+ALPN, passthrough)"
  echo "         ALPN h2       -> nginx TLS 8443 -> Xray gRPC"
  echo "         ALPN http/1.1 -> nginx TLS 8443 -> Xray WS (path)"
  echo "  80  -> HAProxy -> nginx 8080 -> Xray WS non-TLS"
  echo "  445 -> stunnel -> SSH 22 (SSH SSL)"
  echo "  8880-> SSH-WS proxy -> SSH 22 | Dropbear 109/143"
  echo "  BadVPN udpgw: 7100/7200/7300 (127.0.0.1)"
  echo "  SSL: Let's Encrypt acme.sh (fallback self-signed), auto-renew cron"
  echo "  Cron: 00.05 hapus akun expired, 04.00 restart layanan"
  local issuer
  issuer=$(openssl x509 -in /etc/xray/cert.pem -noout -issuer 2>/dev/null | sed 's/.*CN *= *//')
  echo "  Sertifikat: ${issuer:-tidak terbaca}"
}

utility() {
  while true; do
    banner
    echo "  MENU UTILITY"
    echo "  1. Restart Semua Service"
    echo "  2. Restart Xray"
    echo "  3. Cek Port Listening"
    echo "  4. Cek Log Xray (50 baris)"
    echo "  5. Info Arsitektur"
    echo "  0. Kembali"
    read -rp " Pilih: " c
    case $c in
      1) systemctl restart xray nginx haproxy dropbear sshws stunnel4 badvpn@7100 badvpn@7200 badvpn@7300; echo "Selesai.";;
      2) systemctl restart xray; echo "Xray: $(svc xray)";;
      3) ss -tlnp 2>/dev/null | head -40;;
      4) tail -50 /var/log/xray/error.log 2>/dev/null || journalctl -u xray -n 50 --no-pager;;
      5) arch_info;;
      0) return;;
    esac
    read -rp "Enter untuk lanjut..." _
  done
}

cek_vps() {
  banner
  echo " OS       : $(grep PRETTY_NAME /etc/os-release | cut -d'"' -f2)"
  echo " Uptime   : $(uptime -p)"
  echo " Load     : $(cut -d' ' -f1-3 /proc/loadavg)"
  free -h; df -h / | tail -1
  echo " IP Publik: $(curl -s --max-time 5 ifconfig.me || echo '-')"
  ping -c 3 8.8.8.8
}

slowdns_menu() {
  banner
  echo "  MENU SLOWDNS"
  echo "  NS Domain : $NSDOMAIN"
  echo "  Status    : $(svc slowdns)"
  echo "  Catatan   : SlowDNS belum dipasang installer ini (placeholder)."
  echo "  Pastikan record A $NSDOMAIN -> IP VPS (DNS only) di Cloudflare."
}

while true; do
  banner
  echo "  01 MENU SSH        07 SPEEDTEST"
  echo "  02 MENU VMESS      08 MENU UTILITY"
  echo "  03 MENU VLESS      09 REBOOT VPS"
  echo "  04 MENU TROJAN     10 CEK VPS"
  echo "  05 MENU SSWS       11 MENU SLOWDNS"
  echo "  06 MENU TRIAL      00 EXIT MENU"
  echo "────────────────────────────────────────────────"
  read -rp " Pilih menu: " menu
  case $menu in
    1|01) submenu "MENU SSH" ssh;;
    2|02) submenu "MENU VMESS" vmess;;
    3|03) submenu "MENU VLESS" vless;;
    4|04) submenu "MENU TROJAN" trojan;;
    5|05) submenu "MENU SSWS" ss;;
    6|06) trial; read -rp "Enter..." _;;
    7|07) speedtest; read -rp "Enter..." _;;
    8|08) utility;;
    9|09) read -rp "Yakin reboot VPS? (y/n): " y; [ "$y" = y ] && reboot;;
    10) cek_vps; read -rp "Enter..." _;;
    11) slowdns_menu; read -rp "Enter..." _;;
    0|00) echo "Sampai jumpa."; exit 0;;
    *) echo "Pilihan salah."; sleep 1;;
  esac
done
