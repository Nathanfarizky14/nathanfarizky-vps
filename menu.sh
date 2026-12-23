#!/bin/bash
# NATHANFARIZKY VPN PREMIUM - Menu
# Lifetime, tanpa exp/lisensi/whitelist.
BASE=/etc/nathanfarizky
DB=$BASE/accounts.txt
XCONF=/etc/xray/config.json
DOMAIN=$(cat "$BASE/domain" 2>/dev/null || hostname)
NSDOMAIN=$(cat "$BASE/nsdomain" 2>/dev/null || echo "ns.$DOMAIN")
mkdir -p "$BASE"; touch "$DB"

# --- Warna tampilan saja (teks & fungsi tidak berubah) ---
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  R=$'\033[0m'
  C_BOX=$'\033[38;2;167;139;250m'          # violet: bingkai banner
  C_TITLE=$'\033[1;38;2;248;250;252m'      # putih tebal: judul
  C_SUB=$'\033[38;2;148;163;184m'          # abu: subjudul
  C_INFO=$'\033[38;2;226;232;240m'         # putih lembut: info & isi kartu
  C_SEP=$'\033[38;2;100;116;139m'          # abu gelap: garis pemisah
  C_MENU=$'\033[1;38;2;34;211;238m'        # cyan tebal: pilihan menu
  C_HEAD=$'\033[1;38;2;167;139;250m'       # violet tebal: judul submenu
  C_CARD=$'\033[38;2;34;211;238m'          # cyan: bingkai kartu akun
  C_OK=$'\033[38;2;74;222;128m'            # hijau: berhasil
  C_WARN=$'\033[38;2;250;204;21m'          # kuning: peringatan
  C_ERR=$'\033[38;2;248;113;113m'          # merah: kesalahan
  GREEN=$'\033[1;38;2;74;222;128m'         # status ON
  RED=$'\033[1;38;2;248;113;113m'          # status OFF
else
  R=''; C_BOX=''; C_TITLE=''; C_SUB=''; C_INFO=''; C_SEP=''; C_MENU=''
  C_HEAD=''; C_CARD=''; C_OK=''; C_WARN=''; C_ERR=''; GREEN=''; RED=''
fi

svc() { [ "$(systemctl is-active "$1" 2>/dev/null)" = "active" ] && echo "${GREEN}ON ${R}" || echo "${RED}OFF${R}"; }
count() { grep -c "^$1|" "$DB" 2>/dev/null || true; }

banner() {
  clear
  local ram cpu
  ram=$(free -m | awk '/Mem:/{print $3"/"$2" MB"}')
  cpu=$(nproc)
  echo "${C_BOX}╔══════════════════════════════════════════════╗${R}"
  echo "${C_TITLE}║        NATHANFARIZKY VPN PREMIUM             ║${R}"
  echo "${C_SUB}║        Lifetime - Tanpa Masa Aktif           ║${R}"
  echo "${C_BOX}╚══════════════════════════════════════════════╝${R}"
  echo "${C_INFO} Domain     : $DOMAIN${R}"
  echo "${C_INFO} NS Domain  : $NSDOMAIN${R}"
  echo "${C_INFO} SlowDNS    : $(svc slowdns)${R}"
  echo "${C_INFO} RAM        : $ram   CPU: $cpu Core${R}"
  echo "${C_INFO} Tanggal    : $(date '+%d-%m-%Y %H:%M') WIB${R}"
  echo "${C_SEP}────────────────────────────────────────────────${R}"
  echo "${C_INFO} Akun SSH/OVPN : $(count ssh)   VMess: $(count vmess)   VLESS: $(count vless)${R}"
  echo "${C_INFO} Trojan/gRPC   : $(count trojan)   Shadowsocks: $(count ss)${R}"
  echo "${C_SEP}────────────────────────────────────────────────${R}"
  echo "${C_INFO} SSH: $(svc ssh) NGINX: $(svc nginx) XRAY: $(svc xray) WS-ePRO: $(svc sshws)${R}"
  echo "${C_INFO} DROPBEAR: $(svc dropbear) HAPROXY: $(svc haproxy) SLOWDNS: $(svc slowdns)${R}"
  echo "${C_INFO} STUNNEL: $(svc stunnel4) BADVPN: $(svc badvpn@7100)${R}"
  echo "${C_SEP}────────────────────────────────────────────────${R}"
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
  echo "${C_CARD}══════════ AKUN ${proto^^} ══════════${R}"
  echo "${C_INFO} Username : $user${R}"
  echo "${C_INFO} Server   : $DOMAIN${R}"
  echo "${C_INFO} Port TLS : 443   Port non-TLS: 80${R}"
  echo "${C_INFO} Path WS  : $path${R}"
  echo "${C_INFO} gRPC     : ${proto}-grpc${R}"
  echo "${C_INFO} SNI/Host : $DOMAIN${R}"
  echo "${C_INFO} UUID/Pass: $secret${R}"
  echo "${C_INFO} Exp akun : $exp ($days hari)${R}"
  echo "${C_INFO} Link     : $link${R}"
  echo "${C_CARD}══════════════════════════════════${R}"
}

add_xray() { # proto
  local proto=$1 user days secret
  read -rp "Username: " user; [ -z "$user" ] && return
  if grep -q "^$proto|$user|" "$DB"; then echo "${C_WARN}User sudah ada.${R}"; return; fi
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
  echo "${C_OK}Akun $user dihapus.${R}"
}

list_xray() { echo "${C_HEAD}--- Akun $1 (user | exp) ---${R}"; grep "^$1|" "$DB" | cut -d'|' -f2,4; }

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
  echo "${C_CARD}══════════ AKUN SSH ══════════${R}"
  echo "${C_INFO} Username : $user${R}"
  echo "${C_INFO} Password : $pass${R}"
  echo "${C_INFO} Server   : $DOMAIN${R}"
  echo "${C_INFO} Port SSH : 22   Dropbear: 109/143   SSH-WS: 8880${R}"
  echo "${C_INFO} Exp akun : $(date -d "+$days days" '+%d-%m-%Y')${R}"
  echo "${C_CARD}══════════════════════════════${R}"
}
del_ssh() {
  grep "^ssh|" "$DB" | cut -d'|' -f2,4
  local user; read -rp "Username yang dihapus: " user; [ -z "$user" ] && return
  userdel "$user" 2>/dev/null || true
  sed -i "/^ssh|$user|/d" "$DB"; echo "${C_OK}Akun $user dihapus.${R}"
}

submenu() { # judul proto
  while true; do
    banner
    echo "${C_HEAD}  $1${R}"
    echo "${C_MENU}  1. Tambah Akun${R}"
    echo "${C_MENU}  2. Hapus Akun${R}"
    echo "${C_MENU}  3. List Akun${R}"
    echo "${C_MENU}  0. Kembali${R}"
    read -rp " Pilih: " c
    case $c in
      1) if [ "$2" = ssh ]; then add_ssh; else add_xray "$2"; fi;;
      2) if [ "$2" = ssh ]; then del_ssh; else del_xray "$2"; fi;;
      3) if [ "$2" = ssh ]; then grep "^ssh|" "$DB" | cut -d'|' -f2,4; else list_xray "$2"; fi;;
      0) return;;
      *) echo "${C_ERR}Pilihan salah.${R}";;
    esac
    read -rp "Enter untuk lanjut..." _
  done
}

trial() {
  local user="trial$(openssl rand -hex 3)" secret
  secret=$(openssl rand -hex 8)
  xray_edit add trojan "$user" "$secret"
  echo "trojan|$user|$secret|$(date -d '+1 day' '+%Y-%m-%d')" >> "$DB"
  echo "${C_OK}Akun trial Trojan 1 hari:${R}"
  print_xray trojan "$user" "$secret" 1
}

speedtest() {
  if command -v speedtest-cli >/dev/null; then speedtest-cli --simple
  elif [ -n "$(type -P speedtest)" ]; then command speedtest
  else echo "${C_WARN}speedtest-cli belum terpasang. Install: apt-get install -y speedtest-cli${R}"
       ping -c 4 8.8.8.8; fi
}

arch_info() {
  echo "${C_HEAD}  ARSITEKTUR MODERN (tanpa sslh)${R}"
  echo "${C_MENU}  443 -> HAProxy (baca SNI+ALPN, passthrough)${R}"
  echo "${C_INFO}         ALPN h2       -> nginx TLS 8443 -> Xray gRPC${R}"
  echo "${C_INFO}         ALPN http/1.1 -> nginx TLS 8443 -> Xray WS (path)${R}"
  echo "${C_MENU}  80  -> HAProxy -> nginx 8080 -> Xray WS non-TLS${R}"
  echo "${C_MENU}  445 -> stunnel -> SSH 22 (SSH SSL)${R}"
  echo "${C_MENU}  8880-> SSH-WS proxy -> SSH 22 | Dropbear 109/143${R}"
  echo "${C_INFO}  BadVPN udpgw: 7100/7200/7300 (127.0.0.1)${R}"
  echo "${C_INFO}  SSL: Let's Encrypt acme.sh (fallback self-signed), auto-renew cron${R}"
  echo "${C_INFO}  Cron: 00.05 hapus akun expired, 04.00 restart layanan${R}"
  local issuer
  issuer=$(openssl x509 -in /etc/xray/cert.pem -noout -issuer 2>/dev/null | sed 's/.*CN *= *//')
  echo "${C_INFO}  Sertifikat: ${issuer:-tidak terbaca}${R}"
}

utility() {
  while true; do
    banner
    echo "${C_HEAD}  MENU UTILITY${R}"
    echo "${C_MENU}  1. Restart Semua Service${R}"
    echo "${C_MENU}  2. Restart Xray${R}"
    echo "${C_MENU}  3. Cek Port Listening${R}"
    echo "${C_MENU}  4. Cek Log Xray (50 baris)${R}"
    echo "${C_MENU}  5. Info Arsitektur${R}"
    echo "${C_MENU}  0. Kembali${R}"
    read -rp " Pilih: " c
    case $c in
      1) systemctl restart xray nginx haproxy dropbear sshws stunnel4 badvpn@7100 badvpn@7200 badvpn@7300; echo "${C_OK}Selesai.${R}";;
      2) systemctl restart xray; echo "${C_INFO}Xray: $(svc xray)${R}";;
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
  echo "${C_INFO} OS       : $(grep PRETTY_NAME /etc/os-release | cut -d'"' -f2)${R}"
  echo "${C_INFO} Uptime   : $(uptime -p)${R}"
  echo "${C_INFO} Load     : $(cut -d' ' -f1-3 /proc/loadavg)${R}"
  free -h; df -h / | tail -1
  echo "${C_INFO} IP Publik: $(curl -s --max-time 5 ifconfig.me || echo '-')${R}"
  ping -c 3 8.8.8.8
}

slowdns_menu() {
  banner
  echo "${C_HEAD}  MENU SLOWDNS${R}"
  echo "${C_INFO}  NS Domain : $NSDOMAIN${R}"
  echo "${C_INFO}  Status    : $(svc slowdns)${R}"
  echo "${C_WARN}  Catatan   : SlowDNS belum dipasang installer ini (placeholder).${R}"
  echo "${C_WARN}  Pastikan record A $NSDOMAIN -> IP VPS (DNS only) di Cloudflare.${R}"
}

while true; do
  banner
  echo "${C_MENU}  01 MENU SSH        07 SPEEDTEST${R}"
  echo "${C_MENU}  02 MENU VMESS      08 MENU UTILITY${R}"
  echo "${C_MENU}  03 MENU VLESS      09 REBOOT VPS${R}"
  echo "${C_MENU}  04 MENU TROJAN     10 CEK VPS${R}"
  echo "${C_MENU}  05 MENU SSWS       11 MENU SLOWDNS${R}"
  echo "${C_MENU}  06 MENU TRIAL      00 EXIT MENU${R}"
  echo "${C_SEP}────────────────────────────────────────────────${R}"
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
    0|00) echo "${C_OK}Sampai jumpa.${R}"; exit 0;;
    *) echo "${C_ERR}Pilihan salah.${R}"; sleep 1;;
  esac
done
