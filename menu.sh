#!/bin/bash
# NATHANFARIZKY VPN PREMIUM - Menu
# Lisensi per IP: masa aktif dari whitelist GitHub.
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
  C_PINK=$'\033[1;38;2;244;114;182m'       # pink: judul bagian layanan
  GREEN=$'\033[1;38;2;74;222;128m'         # status ON
  RED=$'\033[1;38;2;248;113;113m'          # status OFF
else
  R=''; C_BOX=''; C_TITLE=''; C_SUB=''; C_INFO=''; C_SEP=''; C_MENU=''
  C_HEAD=''; C_CARD=''; C_OK=''; C_WARN=''; C_ERR=''; C_PINK=''; GREEN=''; RED=''
fi

# --- Kunci menu bila lisensi IP kedaluwarsa / tidak terdaftar ---
license_lock() {
  local licfile="$BASE/license" myip line exp today
  if [ ! -s "$licfile" ] || [ -n "$(find "$licfile" -mmin +1440 2>/dev/null)" ]; then
    curl -fsS --max-time 5 https://raw.githubusercontent.com/Nathanfarizky14/nathanfarizky-vps/main/whitelist.txt -o "$licfile.tmp" 2>/dev/null && mv "$licfile.tmp" "$licfile" || rm -f "$licfile.tmp"
  fi
  [ -s "$licfile" ] || return 0
  myip=$(jq -r '.query // empty' "$BASE/ipinfo" 2>/dev/null)
  [ -z "$myip" ] && myip=$(curl -fsS --max-time 5 https://api.ipify.org 2>/dev/null)
  [ -z "$myip" ] && return 0
  line=$(grep -v '^#' "$licfile" | grep -E "^$myip(\||$)" | head -1)
  exp=$(echo "$line" | cut -d'|' -f2)
  today=$(date '+%Y-%m-%d')
  if [ -z "$line" ] || { [ -n "$exp" ] && [ "$exp" != "lifetime" ] && [[ "$exp" < "$today" ]]; }; then
    echo "${C_ERR}==============================================${R}"
    if [ -z "$line" ]; then
      echo "${C_ERR}  IP $myip TIDAK TERDAFTAR${R}"
    else
      echo "${C_ERR}  LISENSI IP $myip SUDAH KEDALUWARSA${R}"
      echo "${C_WARN}  Masa aktif berakhir: $exp${R}"
    fi
    echo "${C_WARN}  Menu dikunci. Perpanjang lisensi:${R}"
    echo "${C_OK}  wa.me/6281241188812${R}"
    echo "${C_ERR}==============================================${R}"
    exit 1
  fi
}

svc() { [ "$(systemctl is-active "$1" 2>/dev/null)" = "active" ] && echo "${GREEN}ON ${R}" || echo "${RED}OFF${R}"; }
count() { grep -c "^$1|" "$DB" 2>/dev/null || true; }

# --- Tampilan menu gaya autoscript premium (hanya tampilan) ---
LINE68=$(printf '━%.0s' {1..68})
hline() { printf '%b%s%b
' "$C_WARN" "$LINE68" "$R"; }
info_row() { printf ' %b%-14s%b = %b%s%b
' "$C_WARN" "$1" "$R" "${3:-$C_MENU}" "$2" "$R"; }
section_title() { # warna teks
  local pad=$(( (68 - ${#2}) / 2 ))
  printf '%*s%b%s%b
' "$pad" '' "$1" "$2" "$R"
}
svc_item() { # label unit (tanpa newline, lebar tetap)
  if [ "$(systemctl is-active "$2" 2>/dev/null)" = "active" ]; then
    printf ' %b%-12s%b : %b%-6s%b' "$C_WARN" "$1" "$R" "$GREEN" "ON" "$R"
  else
    printf ' %b%-12s%b : %b%-6s%b' "$C_WARN" "$1" "$R" "$RED" "OFF" "$R"
  fi
}
acct_row() { # labelkiri jumlah labelkanan nilai
  printf ' %b%-15s%b = %b%-4s%b %b|%b %b%-6s%b = %b%s%b
' \
    "$C_MENU" "$1" "$R" "$C_OK" "$2" "$R" "$C_WARN" "$R" "$C_MENU" "$3" "$R" "$C_PINK" "$4" "$R"
}
menu_pair() { # nomor1 label1 nomor2 label2
  printf ' %b[%s]%b %b%-16s%b %b|%b %b[%s]%b %b%s%b
' \
    "$C_ERR" "$1" "$R" "$C_OK" "$2" "$R" "$C_WARN" "$R" \
    "$C_ERR" "$3" "$R" "$C_OK" "$4" "$R"
}

card_row() { # label nilai warna
  printf ' %b%-12s%b : %b%s%b\n' "$C_WARN" "$1" "$R" "${3:-$C_MENU}" "$2" "$R"
}

banner() {
  [ -t 1 ] && clear
  local os isp city uptime ram cpu ipv4 slowkey ipinfo title underline
  os=$(. /etc/os-release 2>/dev/null; echo "${PRETTY_NAME:-$(uname -s)}")
  # Info IP (ISP/kota/IP publik) di-cache agar menu tidak lambat.
  ipinfo="$BASE/ipinfo"
  if [ ! -s "$ipinfo" ]; then
    if curl -s --max-time 3 'http://ip-api.com/json/?fields=status,city,isp,query' \
        -o "$ipinfo.tmp" 2>/dev/null \
        && grep -q '"status":"success"' "$ipinfo.tmp"; then
      mv "$ipinfo.tmp" "$ipinfo"
    else
      rm -f "$ipinfo.tmp"
    fi
  fi
  if [ -s "$ipinfo" ] && command -v jq >/dev/null; then
    isp=$(jq -r '.isp // "-"' "$ipinfo")
    city=$(jq -r '.city // "-"' "$ipinfo")
    ipv4=$(jq -r '.query // "-"' "$ipinfo")
  else
    isp="-"; city="-"
    ipv4=$(hostname -I 2>/dev/null | awk '{print $1}')
  fi
  uptime=$(uptime -p 2>/dev/null | sed 's/^up //')
  ram=$(free -m | awk '/Mem:/{print $2" MB"}')
  cpu=$(nproc)
  slowkey=$(cat "$BASE/slowdns-key" 2>/dev/null || echo "-")
  title="NATHANFARIZKY VPS PREMIUM"
  printf -v underline '%*s' "${#title}" ''
  underline=${underline// /━}

  hline
  section_title "$C_WARN" "$title"
  printf '%*s%b%s%b
' $(( (68 - ${#title}) / 2 )) '' "$C_WARN" "$underline" "$R"
  info_row "System OS" "$os" "$C_MENU"
  info_row "ISP" "$isp" "$C_OK"
  info_row "City" "$city" "$C_PINK"
  info_row "Uptime" "$uptime" "$C_OK"
  # Masa aktif lisensi IP dari whitelist GitHub (cache 1 hari)
  licfile="$BASE/license"
  if [ ! -s "$licfile" ] || [ -n "$(find "$licfile" -mmin +1440 2>/dev/null)" ]; then
    curl -fsS --max-time 5 https://raw.githubusercontent.com/Nathanfarizky14/nathanfarizky-vps/main/whitelist.txt -o "$licfile.tmp" 2>/dev/null && mv "$licfile.tmp" "$licfile" || rm -f "$licfile.tmp"
  fi
  licline=$(grep -v '^#' "$licfile" 2>/dev/null | grep -E "^$ipv4(\||$)" | head -1)
  licexp=$(echo "$licline" | cut -d'|' -f2)
  licname=$(echo "$licline" | cut -d'|' -f3)
  [ -z "$licname" ] && licname=$(whoami)
  today=$(date '+%Y-%m-%d')
  if [ -z "$licexp" ] || [ "$licexp" = "lifetime" ]; then
    exptext="Lifetime (Active)"; expcolor="$C_OK"
  elif [[ "$licexp" < "$today" ]]; then
    exptext="$licexp (Expired)"; expcolor="$C_ERR"
  else
    sisa=$(( ( $(date -d "$licexp" +%s) - $(date -d "$today" +%s) ) / 86400 ))
    exptext="$licexp (Active, sisa $sisa hari)"; expcolor="$C_OK"
  fi
  printf ' %b%-14s%b = %b%s%b\n' "$C_WARN" "Expired" "$R" "$expcolor" "$exptext" "$R"
  info_row "Domain" "$DOMAIN" "$C_MENU"
  info_row "NS Domain" "$NSDOMAIN" "$C_PINK"
  printf ' %b%-14s%b = %s
' "$C_WARN" "SlowDNS Stts" "$R" "$(svc slowdns)"
  info_row "SlowDNS Key" "$slowkey" "$C_WARN"
  hline
  section_title "$C_MENU" "INFORMATION ACCOUNT ON VPS"
  hline
  acct_row "SSH/OVPN/UDP" "$(count ssh)"    "USER" "$licname"
  acct_row "VMESS/WS/TLS" "$(count vmess)"  "IPV4" "$ipv4"
  acct_row "VLESS/WS/TLS" "$(count vless)"  "RAM"  "$ram"
  acct_row "TROJAN/GRPC"  "$(count trojan)" "CPU"  "$cpu"
  acct_row "SHADOWSOCKS"  "$(count ss)"     "DATE" "$(date '+%d-%m-%Y')"
  hline
  section_title "$C_PINK" "INFORMATION SERVICE ON VPS"
  hline
  svc_item "SSH" ssh;          svc_item "NGINX" nginx;      svc_item "XRAY" xray; echo
  svc_item "WS-ePRO" sshws;    svc_item "DROPBEAR" dropbear; svc_item "HAPROXY" haproxy; echo
  svc_item "SLOWDNS" slowdns;  svc_item "STUNNEL" stunnel4;  svc_item "BADVPN" badvpn@7100; echo
  if ss -tln 2>/dev/null | grep -q ':2053 '; then
    printf ' %b%-12s%b : %b%-6s%b\n' "$C_WARN" "REALITY" "$R" "$GREEN" "ON" "$R"
  else
    printf ' %b%-12s%b : %b%-6s%b\n' "$C_WARN" "REALITY" "$R" "$RED" "OFF" "$R"
  fi
  hline
}

# --- edit config xray: $1=aksi add/del $2=proto $3=user $4=secret ---
xray_edit() {
  python3 - "$1" "$2" "$3" "$4" "$XCONF" <<'PY'
import json, sys
aksi, proto, user, secret, path = sys.argv[1:6]
tags = {f"{proto}-ws", f"{proto}-grpc"}
if proto == "vless": tags.add("vless-reality")
with open(path) as f: cfg = json.load(f)
for ib in cfg["inbounds"]:
    if ib.get("tag") not in tags: continue
    clients = ib["settings"].setdefault("clients", [])
    clients[:] = [c for c in clients if c.get("email") != user]
    if aksi == "add":
        if proto in ("vmess", "vless"):
            c = {"id": secret, "email": user, "level": 0}
            if ib.get("tag") == "vless-reality": c["flow"] = "xtls-rprx-vision"
            clients.append(c)
        elif proto == "trojan":
            clients.append({"password": secret, "email": user, "level": 0})
        elif proto == "ss":
            clients.append({"method": "aes-128-gcm", "password": secret, "email": user, "level": 0})
with open(path, "w") as f: json.dump(cfg, f, indent=2)
# file adu untuk tambah user live via API (tanpa restart)
if aksi == "add":
    if proto in ("vmess", "vless"):
        client = {"id": secret, "email": user, "level": 0}
    elif proto == "trojan":
        client = {"password": secret, "email": user, "level": 0}
    else:
        client = {"method": "aes-128-gcm", "password": secret, "email": user, "level": 0}
    adu_inbounds = []
    for ib in cfg["inbounds"]:
        if ib.get("tag") in tags:
            entry = {k: ib[k] for k in ("tag", "listen", "port", "protocol") if k in ib}
            cl = dict(client)
            if ib.get("tag") == "vless-reality": cl["flow"] = "xtls-rprx-vision"
            entry["settings"] = {"clients": [cl]}
            if proto == "vless":
                entry["settings"]["decryption"] = "none"
            adu_inbounds.append(entry)
    adu = {"inbounds": adu_inbounds}
    with open("/tmp/xray-adu.json", "w") as f: json.dump(adu, f)
PY
  # Terapkan live via Xray API agar koneksi pengguna lain tidak putus.
  # Config file tetap diperbarui di atas untuk persistensi setelah restart/reboot.
  if [ "$1" = "add" ]; then
    xray api adu --server=127.0.0.1:10000 /tmp/xray-adu.json >/dev/null 2>&1 || systemctl restart xray
    rm -f /tmp/xray-adu.json
  else
    xray api rmu --server=127.0.0.1:10000 -tag="$2-ws" "$3" >/dev/null 2>&1
    xray api rmu --server=127.0.0.1:10000 -tag="$2-grpc" "$3" >/dev/null 2>&1
    if [ "$2" = vless ]; then xray api rmu --server=127.0.0.1:10000 -tag="vless-reality" "$3" >/dev/null 2>&1; fi
  fi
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
  card_row "Username" "$user" "$C_OK"
  card_row "Server" "$DOMAIN" "$C_MENU"
  card_row "Port TLS" "443   Port non-TLS: 80" "$C_PINK"
  card_row "Path WS" "$path" "$C_OK"
  card_row "gRPC" "${proto}-grpc" "$C_MENU"
  card_row "SNI/Host" "$DOMAIN" "$C_PINK"
  card_row "UUID/Pass" "$secret" "$C_WARN"
  card_row "Exp akun" "$exp ($days hari)" "$C_OK"
  card_row "Link" "$link" "$C_MENU"
  if [ "$proto" = vless ] && [ -s "$BASE/reality.pub" ]; then
    local rpub rsid
    rpub=$(cat "$BASE/reality.pub"); rsid=$(cat "$BASE/reality.sid" 2>/dev/null)
    card_row "Reality" "Port 2053  SNI: www.microsoft.com" "$C_PINK"
    card_row "Link Reality" "vless://$secret@$DOMAIN:2053?encryption=none&security=reality&sni=www.microsoft.com&fp=chrome&pbk=$rpub&sid=$rsid&type=tcp&flow=xtls-rprx-vision#$user-reality" "$C_MENU"
  fi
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
  if ! grep -q "^$proto|$user|" "$DB"; then echo "${C_WARN}Akun $user tidak ditemukan. Ketik username persis seperti di list, bukan nomor urut.${R}"; return; fi
  xray_edit del "$proto" "$user" ""
  sed -i "/^$proto|$user|/d" "$DB"
  echo "${C_OK}Akun $user dihapus.${R}"
}

list_ssh() {
  echo "${C_HEAD}--- List Akun SSH ---${R}"
  printf ' %b%-4s %-16s %-16s %-12s %s%b\n' "$C_WARN" "No" "Username" "Password" "Exp" "Sisa" "$R"
  local n=0 user pass exp sisa today
  today=$(date '+%Y-%m-%d')
  while IFS='|' read -r _ user pass exp; do
    [ -z "$user" ] && continue
    n=$((n+1))
    sisa=$(( ( $(date -d "$exp" +%s) - $(date -d "$today" +%s) ) / 86400 ))
    printf ' %b%-4s%b %b%-16s%b %b%-16s%b %b%-12s%b %b%s hari%b\n' \
      "$C_ERR" "$n" "$R" "$C_OK" "$user" "$R" "$C_WARN" "$pass" "$R" "$C_MENU" "$exp" "$R" "$C_PINK" "$sisa" "$R"
  done <<EOF
$(grep "^ssh|" "$DB")
EOF
  [ "$n" = 0 ] && echo "${C_WARN} Belum ada akun SSH.${R}"
}

list_xray() {
  echo "${C_HEAD}--- List Akun $1 ---${R}"
  printf ' %b%-4s %-16s %-12s %s%b\n' "$C_WARN" "No" "Username" "Exp" "Sisa" "$R"
  local n=0 user exp sisa today
  today=$(date '+%Y-%m-%d')
  while IFS='|' read -r _ user _ exp; do
    [ -z "$user" ] && continue
    n=$((n+1))
    sisa=$(( ( $(date -d "$exp" +%s) - $(date -d "$today" +%s) ) / 86400 ))
    printf ' %b%-4s%b %b%-16s%b %b%-12s%b %b%s hari%b\n' \
      "$C_ERR" "$n" "$R" "$C_OK" "$user" "$R" "$C_MENU" "$exp" "$R" "$C_PINK" "$sisa" "$R"
  done <<EOF
$(grep "^$1|" "$DB")
EOF
  [ "$n" = 0 ] && echo "${C_WARN} Belum ada akun $1.${R}"
}

print_ssh() { # user pass days
  echo "${C_CARD}══════════ AKUN SSH ══════════${R}"
  card_row "Username" "$1" "$C_OK"
  card_row "Password" "$2" "$C_WARN"
  card_row "Server" "$DOMAIN" "$C_MENU"
  card_row "Port SSH" "22   Dropbear: 109/143" "$C_PINK"
  card_row "SSH-SSL" "443 444 445 777 8443" "$C_OK"
  card_row "SSH-WS" "80 8080 8880 (/ssh-ws)  WSS: 443" "$C_MENU"
  card_row "Proxy" "8000 8080 3128 (Squid)" "$C_PINK"
  card_row "SlowDNS" "$NSDOMAIN" "$C_OK"
  echo "${C_HEAD} Format HTTP Custom (domain sama):${R}"
  card_row "443 WSS" "$DOMAIN:443@$1:$2" "$C_OK"
  echo "${C_WARN}              (centang SSL + Use Payload)${R}"
  card_row "80 WS" "$DOMAIN:80@$1:$2" "$C_MENU"
  echo "${C_WARN}              (centang Use Payload, tanpa SSL)${R}"
  card_row "Payload" "GET /ssh-ws HTTP/1.1[crlf]Host: $DOMAIN[crlf]Upgrade: websocket[crlf]Connection: Upgrade[crlf][crlf]" "$C_PINK"
  card_row "Exp akun" "$(date -d "+$3 days" '+%d-%m-%Y')" "$C_OK"
  echo "${C_CARD}══════════════════════════════${R}"
}

add_ssh() {
  local user pass days
  read -rp "Username: " user; [ -z "$user" ] && return
  read -rp "Password: " pass; [ -z "$pass" ] && return
  read -rp "Masa aktif akun (hari) [30]: " days; days=${days:-30}
  id "$user" >/dev/null 2>&1 || useradd -M -s /bin/false "$user"
  echo "$user:$pass" | chpasswd
  chage -E "$(date -d "+$days days" '+%Y-%m-%d')" "$user" 2>/dev/null || true
  sed -i "/^ssh|$user|/d" "$DB"
  echo "ssh|$user|$pass|$(date -d "+$days days" '+%Y-%m-%d')" >> "$DB"
  print_ssh "$user" "$pass" "$days"
}
del_ssh() {
  list_ssh
  local user; read -rp "Username yang dihapus: " user; [ -z "$user" ] && return
  if ! grep -q "^ssh|$user|" "$DB"; then echo "${C_WARN}Akun $user tidak ditemukan. Ketik username persis seperti di list, bukan nomor urut.${R}"; return; fi
  userdel "$user" 2>/dev/null || true
  sed -i "/^ssh|$user|/d" "$DB"; echo "${C_OK}Akun $user dihapus.${R}"
}

reality_info() {
  banner
  echo "${C_HEAD}  VLESS REALITY${R}"
  if ss -tln 2>/dev/null | grep -q ':2053 '; then
    card_row "Status" "ON" "$C_OK"
  else
    card_row "Status" "OFF" "$C_ERR"
  fi
  card_row "Server" "$DOMAIN" "$C_MENU"
  card_row "Port" "2053" "$C_PINK"
  card_row "SNI" "www.microsoft.com" "$C_OK"
  card_row "Flow" "xtls-rprx-vision" "$C_MENU"
  card_row "Public Key" "$(cat "$BASE/reality.pub" 2>/dev/null)" "$C_WARN"
  card_row "Short ID" "$(cat "$BASE/reality.sid" 2>/dev/null)" "$C_WARN"
  echo "${C_INFO}  Akun VLESS dibuat dari menu 03 > 1 Tambah Akun,${R}"
  echo "${C_INFO}  Link Reality-nya langsung tampil di kartu akun.${R}"
}

submenu() { # judul proto
  while true; do
    banner
    echo "${C_HEAD}  $1${R}"
    echo "${C_MENU}  1. Tambah Akun${R}"
    echo "${C_MENU}  2. Hapus Akun${R}"
    echo "${C_MENU}  3. List Akun${R}"
    if [ "$2" = vless ]; then echo "${C_MENU}  4. Info VLESS Reality${R}"; fi
    echo "${C_MENU}  0. Kembali${R}"
    read -rp " Pilih: " c
    case $c in
      1) if [ "$2" = ssh ]; then add_ssh; else add_xray "$2"; fi;;
      2) if [ "$2" = ssh ]; then del_ssh; else del_xray "$2"; fi;;
      3) if [ "$2" = ssh ]; then list_ssh; else list_xray "$2"; fi;;
      4) if [ "$2" = vless ]; then reality_info; else echo "${C_ERR}Pilihan salah.${R}"; fi;;
      0) return;;
      *) echo "${C_ERR}Pilihan salah.${R}";;
    esac
    read -rp "Enter untuk lanjut..." _
  done
}

trial_create() { # proto days
  local proto=$1 days=$2 user secret pass
  user="trial$(openssl rand -hex 3)"
  if [ "$proto" = ssh ]; then
    pass=$(openssl rand -hex 4)
    id "$user" >/dev/null 2>&1 || useradd -M -s /bin/false "$user"
    echo "$user:$pass" | chpasswd
    chage -E "$(date -d "+$days days" '+%Y-%m-%d')" "$user" 2>/dev/null || true
    echo "ssh|$user|$pass|$(date -d "+$days days" '+%Y-%m-%d')" >> "$DB"
    echo "${C_OK}Akun trial SSH $days hari:${R}"
    print_ssh "$user" "$pass" "$days"
  else
    if [ "$proto" = vmess ] || [ "$proto" = vless ]; then
      secret=$(cat /proc/sys/kernel/random/uuid)
    else
      secret=$(openssl rand -hex 8)
    fi
    xray_edit add "$proto" "$user" "$secret"
    echo "$proto|$user|$secret|$(date -d "+$days days" '+%Y-%m-%d')" >> "$DB"
    echo "${C_OK}Akun trial ${proto^^} $days hari:${R}"
    print_xray "$proto" "$user" "$secret" "$days"
  fi
}

trial_delete() {
  echo "${C_HEAD}--- List Akun Trial ---${R}"
  printf ' %b%-4s %-10s %-16s %-12s %s%b\n' "$C_WARN" "No" "Proto" "Username" "Exp" "Sisa" "$R"
  local n=0 proto user exp sisa today
  today=$(date '+%Y-%m-%d')
  while IFS='|' read -r proto user _ exp; do
    [ -z "$user" ] && continue
    n=$((n+1))
    sisa=$(( ( $(date -d "$exp" +%s) - $(date -d "$today" +%s) ) / 86400 ))
    printf ' %b%-4s%b %b%-10s%b %b%-16s%b %b%-12s%b %b%s hari%b\n' \
      "$C_ERR" "$n" "$R" "$C_MENU" "$proto" "$R" "$C_OK" "$user" "$R" "$C_MENU" "$exp" "$R" "$C_PINK" "$sisa" "$R"
  done <<EOF
$(grep -E '^[a-z]+\|trial' "$DB")
EOF
  if [ "$n" = 0 ]; then echo "${C_WARN} Belum ada akun trial.${R}"; return; fi
  read -rp "Username trial yang dihapus: " user
  [ -z "$user" ] && return
  proto=$(grep -E "^[a-z]+\|$user\|" "$DB" | cut -d'|' -f1 | head -1)
  case "$user" in trial*) ;; *) proto="";; esac
  if [ -z "$proto" ]; then echo "${C_WARN}Akun trial $user tidak ditemukan. Ketik username persis seperti di list.${R}"; return; fi
  if [ "$proto" = ssh ]; then
    userdel "$user" 2>/dev/null || true
  else
    xray_edit del "$proto" "$user" ""
  fi
  sed -i "/^$proto|$user|/d" "$DB"
  echo "${C_OK}Akun trial $user ($proto) dihapus.${R}"
}

trial() {
  local c days proto
  while true; do
    banner
    echo "${C_HEAD}  MENU TRIAL${R}"
    printf ' %b[1]%b %bTrial 1 hari%b\n' "$C_ERR" "$R" "$C_OK" "$R"
    printf ' %b[2]%b %bTrial 2 hari%b\n' "$C_ERR" "$R" "$C_OK" "$R"
    printf ' %b[3]%b %bTrial 3 hari%b\n' "$C_ERR" "$R" "$C_OK" "$R"
    printf ' %b[4]%b %bHapus Trial%b\n' "$C_ERR" "$R" "$C_WARN" "$R"
    printf ' %b[0]%b %bKembali%b\n' "$C_ERR" "$R" "$C_OK" "$R"
    read -rp " Pilih: " c
    case $c in
      1) days=1;; 2) days=2;; 3) days=3;;
      4) trial_delete; read -rp "Enter untuk lanjut..." _; continue;;
      0) return;;
      *) echo "${C_ERR}Pilihan salah.${R}"; sleep 1; continue;;
    esac
    echo "${C_HEAD}  Trial $days hari, pilih protokol:${R}"
    printf ' %b[1]%b %bSSH%b\n' "$C_ERR" "$R" "$C_OK" "$R"
    printf ' %b[2]%b %bVMess%b\n' "$C_ERR" "$R" "$C_OK" "$R"
    printf ' %b[3]%b %bVLESS%b\n' "$C_ERR" "$R" "$C_OK" "$R"
    printf ' %b[4]%b %bTrojan%b\n' "$C_ERR" "$R" "$C_OK" "$R"
    printf ' %b[5]%b %bSSWS%b\n' "$C_ERR" "$R" "$C_OK" "$R"
    printf ' %b[0]%b %bKembali%b\n' "$C_ERR" "$R" "$C_OK" "$R"
    read -rp " Pilih: " c
    case $c in
      1) proto=ssh;; 2) proto=vmess;; 3) proto=vless;; 4) proto=trojan;; 5) proto=ss;;
      0) continue;;
      *) echo "${C_ERR}Pilihan salah.${R}"; sleep 1; continue;;
    esac
    trial_create "$proto" "$days"
    read -rp "Enter untuk lanjut..." _
  done
}

speedtest() {
  banner
  echo "${C_HEAD}  SPEEDTEST VPS${R}"
  echo "${C_WARN}  Mengukur ke server Cloudflare terdekat...${R}"
  python3 - <<'SPEEDPY'
import subprocess, time, urllib.request, os
E=chr(27)
G=E+'[1;32m'; Y=E+'[1;33m'; C=E+'[1;36m'; M=E+'[1;35m'; R=E+'[1;31m'; X=E+'[0m'
def bar(mbps):
    n=max(1,min(30,int(mbps/10)))
    return '#'*n + '-'*(30-n)
def rating(mbps):
    if mbps>=200: return G+'Sangat Cepat'+X
    if mbps>=100: return G+'Cepat'+X
    if mbps>=50: return C+'Bagus'+X
    if mbps>=20: return Y+'Sedang'+X
    return R+'Lambat'+X
# Ping
try:
    out=subprocess.check_output(['ping','-c','5','-q','1.1.1.1'],text=True,timeout=20)
    avg=[l for l in out.splitlines() if 'avg' in l][0].split('/')[4]
    print(f" {Y}Ping     :{X} {G}{avg} ms{X}  (1.1.1.1)")
except Exception:
    print(f" {Y}Ping     :{X} {R}gagal{X}")
# Download 25 MB
try:
    url='https://speed.cloudflare.com/__down?bytes=25000000'
    t=time.time(); total=0
    req=urllib.request.Request(url,headers={'User-Agent':'Mozilla/5.0'})
    with urllib.request.urlopen(req,timeout=60) as r:
        while True:
            d=r.read(262144)
            if not d: break
            total+=len(d)
    dt=time.time()-t; mbps=total*8/dt/1e6
    print(f" {Y}Download :{X} {C}{mbps:.2f} Mbps{X}  {rating(mbps)}")
    print(f" {C}[{bar(mbps)}]{X}")
except Exception as e:
    print(f" {Y}Download :{X} {R}gagal ({e}){X}")
# Upload 10 MB
try:
    data=os.urandom(10000000)
    req=urllib.request.Request('https://speed.cloudflare.com/__up',data=data,method='POST',headers={'User-Agent':'Mozilla/5.0'})
    t=time.time()
    with urllib.request.urlopen(req,timeout=60) as r:
        r.read()
    dt=time.time()-t; mbps=len(data)*8/dt/1e6
    print(f" {Y}Upload   :{X} {M}{mbps:.2f} Mbps{X}  {rating(mbps)}")
    print(f" {M}[{bar(mbps)}]{X}")
except Exception as e:
    print(f" {Y}Upload   :{X} {R}gagal ({e}){X}")
print(f" {G}Selesai.{X}")
SPEEDPY
}

arch_info() {
  echo "${C_HEAD}  ARSITEKTUR MODERN (tanpa sslh)${R}"
  echo "${C_MENU}  443 -> HAProxy (baca SNI+ALPN, passthrough)${R}"
  echo "${C_INFO}         ALPN h2       -> nginx TLS 8443 -> Xray gRPC${R}"
  echo "${C_INFO}         ALPN http/1.1 -> nginx TLS 8443 -> Xray WS (path)${R}"
  echo "${C_MENU}  80  -> HAProxy -> nginx -> Xray WS / SSH-WS (/ssh-ws)${R}"
  echo "${C_MENU}  8080-> HAProxy: CONNECT->Squid, WS->nginx${R}"
  echo "${C_MENU}  443 SNI ssh.* + 444/445/777/8443 -> stunnel -> SSH 22${R}"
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
      1) systemctl restart xray nginx haproxy dropbear sshws stunnel4 squid badvpn@7100 badvpn@7200 badvpn@7300; echo "${C_OK}Selesai.${R}";;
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
  echo "${C_HEAD}  CEK VPS${R}"
  echo "${C_WARN} OS       : ${C_MENU}$(grep PRETTY_NAME /etc/os-release | cut -d'"' -f2)${R}"
  echo "${C_WARN} Uptime   : ${C_OK}$(uptime -p)${R}"
  echo "${C_WARN} Load     : ${C_PINK}$(cut -d' ' -f1-3 /proc/loadavg)${R}"
  echo "${C_WARN} RAM      : ${C_MENU}$(free -h | awk '/Mem:/{print $3" / "$2" (bebas "$7")"}')${R}"
  echo "${C_WARN} Disk     : ${C_OK}$(df -h / | awk 'NR==2{print $3" / "$2" ("$5" terpakai)"}')${R}"
  echo "${C_WARN} IP Publik: ${C_PINK}$(curl -s --max-time 5 ifconfig.me || echo '-')${R}"
  echo "${C_HEAD}  Ping 8.8.8.8:${R}"
  ping -c 3 8.8.8.8 | while IFS= read -r line; do echo "${C_MENU} $line${R}"; done
}

slowdns_install_binary() {
  [ -x /usr/local/bin/dnstt-server ] && return 0
  echo "${C_INFO}Mengunduh & membangun dnstt-server (sekali saja, mohon tunggu)...${R}"
  local arch gover=1.22.12 tmp
  case "$(uname -m)" in
    x86_64) arch=amd64;;
    aarch64|arm64) arch=arm64;;
    *) echo "${C_ERR}Arsitektur $(uname -m) tidak didukung.${R}"; return 1;;
  esac
  command -v git >/dev/null || { apt-get update -y && apt-get install -y git; } || return 1
  tmp=$(mktemp -d)
  if ! curl -fsSL "https://go.dev/dl/go${gover}.linux-${arch}.tar.gz" -o "$tmp/go.tgz"; then
    echo "${C_ERR}Gagal mengunduh Go.${R}"; rm -rf "$tmp"; return 1
  fi
  tar -C "$tmp" -xzf "$tmp/go.tgz" || { rm -rf "$tmp"; return 1; }
  git clone https://www.bamsoftware.com/git/dnstt.git "$tmp/dnstt" >/dev/null 2>&1 || { echo "${C_ERR}Gagal mengunduh source dnstt.${R}"; rm -rf "$tmp"; return 1; }
  (cd "$tmp/dnstt/dnstt-server" && HOME="$tmp" GOPATH="$tmp/gopath" GOCACHE="$tmp/gocache" "$tmp/go/bin/go" build -trimpath -ldflags="-s -w" -o /usr/local/bin/dnstt-server .) || { echo "${C_ERR}Gagal membangun dnstt-server.${R}"; rm -rf "$tmp"; return 1; }
  chmod +x /usr/local/bin/dnstt-server
  rm -rf "$tmp"
  echo "${C_OK}dnstt-server terpasang.${R}"
}

slowdns_enable() {
  slowdns_install_binary || return 1
  if [ ! -s "$BASE/slowdns.key" ] || [ ! -s "$BASE/slowdns.pub" ]; then
    /usr/local/bin/dnstt-server -gen-key -privkey-file "$BASE/slowdns.key" -pubkey-file "$BASE/slowdns.pub" >/dev/null || return 1
    chmod 600 "$BASE/slowdns.key"
  fi
  cp "$BASE/slowdns.pub" "$BASE/slowdns-key"
  cat > /etc/systemd/system/slowdns.service <<EOF
[Unit]
Description=SlowDNS (dnstt) Nathanfarizky
After=network.target

[Service]
Type=simple
ExecStartPre=/bin/sh -c "/usr/sbin/iptables -t nat -C PREROUTING -p udp --dport 53 -j REDIRECT --to-ports 5300 2>/dev/null || /usr/sbin/iptables -t nat -A PREROUTING -p udp --dport 53 -j REDIRECT --to-ports 5300"
ExecStart=/usr/local/bin/dnstt-server -udp :5300 -privkey-file $BASE/slowdns.key $NSDOMAIN 127.0.0.1:109
ExecStopPost=/bin/sh -c "/usr/sbin/iptables -t nat -D PREROUTING -p udp --dport 53 -j REDIRECT --to-ports 5300 2>/dev/null || true"
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF
  systemctl daemon-reload
  systemctl enable slowdns >/dev/null 2>&1
  systemctl restart slowdns
  sleep 2
  if [ "$(systemctl is-active slowdns)" = "active" ]; then
    echo "${C_OK}SlowDNS AKTIF.${R}"
    slowdns_info
  else
    echo "${C_ERR}SlowDNS gagal aktif. Cek: journalctl -u slowdns -n 30${R}"
    return 1
  fi
}

slowdns_disable() {
  systemctl disable --now slowdns >/dev/null 2>&1
  echo "${C_WARN}SlowDNS dinonaktifkan.${R}"
}

slowdns_info() {
  echo "${C_INFO}  Status     : $(svc slowdns)${R}"
  echo "${C_INFO}  NS Domain  : $NSDOMAIN${R}"
  echo "${C_INFO}  Public Key : $(cat "$BASE/slowdns.pub" 2>/dev/null || echo '-')${R}"
  echo "${C_INFO}  Port       : UDP 53 -> 5300, forward ke Dropbear 109${R}"
  echo "${C_WARN}  DNS wajib  : record NS $NSDOMAIN -> $DOMAIN${R}"
  echo "${C_WARN}               record A $DOMAIN -> IP VPS (DNS only)${R}"
}

slowdns_menu() {
  while true; do
    banner
    echo "${C_HEAD}  MENU SLOWDNS${R}"
    slowdns_info
    echo
    echo "${C_MENU}  [1]${R} ${C_OK}Aktifkan SlowDNS${R}"
    echo "${C_MENU}  [2]${R} ${C_OK}Nonaktifkan SlowDNS${R}"
    echo "${C_MENU}  [0]${R} ${C_OK}Kembali${R}"
    read -rp "Pilih: " c
    case $c in
      1) slowdns_enable; read -rp "Enter..." _;;
      2) slowdns_disable; read -rp "Enter..." _;;
      0) break;;
      *) echo "${C_ERR}Pilihan salah.${R}"; sleep 1;;
    esac
  done
}

license_lock
while true; do
  banner
  section_title "$C_OK" "ALL FITUR SC TUNNELING"
  hline
  menu_pair 01 "MENU SSH"    07 "SPEEDTEST"
  menu_pair 02 "MENU VMESS"  08 "MENU UTILITY"
  menu_pair 03 "MENU VLESS"  09 "REBOOT VPS"
  menu_pair 04 "MENU TROJAN" 10 "CEK VPS"
  menu_pair 05 "MENU SSWS"   11 "MENU SLOWDNS"
  menu_pair 06 "MENU TRIAL"  00 "EXIT MENU"
  hline
  echo
  read -rp "PILIH MENU DENGAN CARA KETIK ANGKA : " menu
  case $menu in
    1|01) submenu "MENU SSH" ssh;;
    2|02) submenu "MENU VMESS" vmess;;
    3|03) submenu "MENU VLESS" vless;;
    4|04) submenu "MENU TROJAN" trojan;;
    5|05) submenu "MENU SSWS" ss;;
    6|06) trial;;
    7|07) speedtest; read -rp "Enter..." _;;
    8|08) utility;;
    9|09) read -rp "Yakin reboot VPS? (y/n): " y; [ "$y" = y ] && reboot;;
    10) cek_vps; read -rp "Enter..." _;;
    11) slowdns_menu;;
    0|00) echo "${C_OK}Sampai jumpa.${R}"; exit 0;;
    *) echo "${C_ERR}Pilihan salah.${R}"; sleep 1;;
  esac
done
