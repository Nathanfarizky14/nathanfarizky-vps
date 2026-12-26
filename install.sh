#!/bin/bash
# ============================================================
#  NATHANFARIZKY VPN PREMIUM - Installer
#  Install hanya untuk IP yang terdaftar (whitelist GitHub).
#  Script terbuka (auditable): baca dulu sebelum menjalankan.
#  TIDAK melakukan: apt upgrade/dist-upgrade, upgrade kernel,
#  reboot otomatis, mengubah root login / konfigurasi sshd.
# ============================================================
set -e

# URL raw repo GitHub (tanpa garis miring akhir), contoh:
# REPO_RAW="https://raw.githubusercontent.com/USERNAME/nathanfarizky-vps/main"
# Diisi setelah repo dibuat. Dipakai untuk mengunduh menu.sh bila
# install.sh dijalankan satu perintah dari link GitHub raw
# (curl -fsSL "$REPO_RAW/install.sh" | bash) tanpa file lokal.
REPO_RAW="https://raw.githubusercontent.com/Nathanfarizky14/nathanfarizky-vps/main"

if [ "$(id -u)" -ne 0 ]; then
  echo "Jalankan sebagai root: sudo bash install.sh"
  exit 1
fi

# ---------- Lisensi IP (whitelist GitHub) ----------
# Hanya IP yang terdaftar di whitelist.txt repo yang boleh install.
WHITELIST_URL="https://raw.githubusercontent.com/Nathanfarizky14/nathanfarizky-vps/main/whitelist.txt"
MYIP="$(curl -fsS --max-time 15 https://api.ipify.org 2>/dev/null || curl -fsS --max-time 15 https://icanhazip.com 2>/dev/null || true)"
MYIP="$(echo "$MYIP" | tr -d ' \r\n')"
if [ -z "$MYIP" ]; then
  echo "ERROR: tidak bisa mendeteksi IP publik VPS. Cek koneksi internet lalu coba lagi."
  exit 1
fi
WHITELIST="$(curl -fsS --max-time 15 "$WHITELIST_URL" 2>/dev/null || true)"
if [ -z "$WHITELIST" ]; then
  echo "ERROR: tidak bisa mengambil daftar lisensi. Coba lagi nanti."
  exit 1
fi
LIC_LINE="$(echo "$WHITELIST" | grep -v '^#' | grep -E "^$MYIP(\||$)" | head -1)"
if [ -z "$LIC_LINE" ]; then
  echo "=============================================="
  echo "  IP $MYIP TIDAK TERDAFTAR"
  echo "  Script ini hanya untuk IP yang terdaftar."
  echo "  Beli lisensi: wa.me/6281241188812"
  echo "=============================================="
  exit 1
fi
LIC_EXP="$(echo "$LIC_LINE" | cut -d'|' -f2)"
LIC_NAME="$(echo "$LIC_LINE" | cut -d'|' -f3)"
TODAY="$(date '+%Y-%m-%d')"
if [ -n "$LIC_EXP" ] && [ "$LIC_EXP" != "lifetime" ] && [[ "$LIC_EXP" < "$TODAY" ]]; then
  echo "=============================================="
  echo "  LISENSI IP $MYIP SUDAH KEDALUWARSA"
  echo "  Masa aktif berakhir: $LIC_EXP"
  echo "  Perpanjang lisensi: wa.me/6281241188812"
  echo "=============================================="
  exit 1
fi
echo "Lisensi IP OK: $MYIP ${LIC_NAME:+($LIC_NAME)} masa aktif: ${LIC_EXP:-lifetime}"

echo "=============================================="
echo "   NATHANFARIZKY VPN PREMIUM - INSTALLER"
echo "   Lisensi per IP VPS"
echo "=============================================="
# Baca dari terminal langsung agar tetap bisa ditanya saat dijalankan
# lewat pipa: curl -fsSL <RAW>/install.sh | bash
if (exec 3</dev/tty) 2>/dev/null; then TTYIN=/dev/tty; else TTYIN=/dev/stdin; fi
[ -z "$DOMAIN" ] && read -rp "Domain VPS (contoh: sgp01.domainmu.biz.id): " DOMAIN < "$TTYIN"
[ -z "$NSDOMAIN" ] && read -rp "NS domain SlowDNS (contoh: ns.sgp01.domainmu.biz.id): " NSDOMAIN < "$TTYIN"
if [ -z "$DOMAIN" ]; then echo "Domain wajib diisi."; exit 1; fi
[ -z "$NSDOMAIN" ] && NSDOMAIN="ns.$DOMAIN"
# Subdomain khusus SSH SSL di port 443 (SNI): ssh.<domain-induk>
# Contoh DOMAIN=musevps.nathanfarizky.biz.id -> ssh.nathanfarizky.biz.id
# Buat record A DNS-only untuk subdomain ini mengarah ke IP VPS.
case "$DOMAIN" in
  *.*.*) SSHDOMAIN="ssh.${DOMAIN#*.}" ;;
  *)     SSHDOMAIN="ssh.$DOMAIN" ;;
esac

export DEBIAN_FRONTEND=noninteractive
apt-get update -y
# Hanya install paket yang diperlukan, TANPA upgrade sistem/kernel.
apt-get install -y nginx dropbear haproxy stunnel4 squid jq python3 curl unzip openssl ca-certificates cron socat iptables
# Alat build hanya untuk BadVPN udpgw (tanpa upgrade sistem/kernel).
apt-get install -y cmake gcc make git || echo "PERINGATAN: alat build BadVPN gagal dipasang, BadVPN dilewati."

# ---------- Direktori & data ----------
mkdir -p /etc/nathanfarizky /etc/xray /var/log/xray
echo "$DOMAIN"   > /etc/nathanfarizky/domain
echo "$NSDOMAIN" > /etc/nathanfarizky/nsdomain
touch /etc/nathanfarizky/accounts.txt
chmod 600 /etc/nathanfarizky/accounts.txt

# ---------- Sertifikat: Let's Encrypt via acme.sh, fallback self-signed ----------
# PENTING: saat penerbitan, record domain di Cloudflare harus DNS only
# (awan abu-abu), bukan Proxied, supaya validasi HTTP-01 sampai ke VPS.
# Mode standalone memakai port 80 sesaat, jadi nginx/haproxy dihentikan dulu.
systemctl stop nginx haproxy >/dev/null 2>&1 || true
CERT_OK=0
if [ ! -x /root/.acme.sh/acme.sh ]; then
  TMPD=$(mktemp -d)
  if git clone --depth 1 https://github.com/acmesh-official/acme.sh.git "$TMPD/acme" >/dev/null 2>&1; then
    (cd "$TMPD/acme" && ./acme.sh --install --home /root/.acme.sh --no-cron --no-profile >/dev/null 2>&1) || true
  fi
  rm -rf "$TMPD"
fi
if [ -x /root/.acme.sh/acme.sh ]; then
  /root/.acme.sh/acme.sh --set-default-ca --server letsencrypt >/dev/null 2>&1 || true
  if /root/.acme.sh/acme.sh --issue --standalone -d "$DOMAIN" --keylength ec-384; then
    if /root/.acme.sh/acme.sh --install-cert -d "$DOMAIN" --ecc \
        --key-file /etc/xray/key.pem --fullchain-file /etc/xray/cert.pem \
        --reloadcmd "systemctl reload nginx 2>/dev/null || systemctl restart nginx"; then
      CERT_OK=1
      echo "Sertifikat Let's Encrypt terpasang untuk $DOMAIN."
    fi
  fi
fi
if [ "$CERT_OK" -ne 1 ]; then
  echo "PERINGATAN: Let's Encrypt gagal (cek DNS only / port 80). Pakai self-signed."
  if [ ! -f /etc/xray/cert.pem ]; then
    openssl req -x509 -nodes -newkey rsa:2048 -days 3650 \
      -keyout /etc/xray/key.pem -out /etc/xray/cert.pem \
      -subj "/CN=$DOMAIN" \
      -addext "subjectAltName=DNS:$DOMAIN,DNS:*.$DOMAIN" 2>/dev/null || \
    openssl req -x509 -nodes -newkey rsa:2048 -days 3650 \
      -keyout /etc/xray/key.pem -out /etc/xray/cert.pem -subj "/CN=$DOMAIN"
  fi
fi
chmod 600 /etc/xray/key.pem 2>/dev/null || true
# Perpanjangan sertifikat harus lewat webroot, BUKAN standalone lagi:
# setelah instalasi selesai port 80 dipegang HAProxy, jadi renewal
# standalone (Le_Webroot='no') akan gagal bind port 80 dan sertifikat
# kedaluwarsa ~90 hari setelah terbit, mematikan semua jalur TLS 443.
# Ubah conf acme.sh agar renewal menulis file challenge ke
# /var/www/html/.well-known/acme-challenge/ yang disajikan nginx
# (location khusus di server HTTP 18080 di bawah), tanpa menghentikan
# layanan apa pun. Penerbitan pertama tetap standalone seperti di atas.
mkdir -p /var/www/html/.well-known/acme-challenge
ACME_CONF="/root/.acme.sh/${DOMAIN}_ecc/${DOMAIN}.conf"
if [ "$CERT_OK" -eq 1 ] && [ -f "$ACME_CONF" ]; then
  sed -i "s|^Le_Webroot='no'$|Le_Webroot='/var/www/html'|" "$ACME_CONF"
  echo "Perpanjangan sertifikat diatur lewat webroot /var/www/html."
fi
# Cron perpanjangan acme.sh (hanya berguna bila sertifikat LE berhasil).
if [ -x /root/.acme.sh/acme.sh ]; then
  (crontab -l 2>/dev/null | grep -v 'acme.sh --cron'; \
   echo '17 3 * * * /root/.acme.sh/acme.sh --cron --home /root/.acme.sh >/dev/null 2>&1') | crontab - || true
fi

# ---------- Xray ----------
if [ ! -x /usr/local/bin/xray ]; then
  TMPD=$(mktemp -d)
  curl -fsSL -o "$TMPD/xray.zip" \
    https://github.com/XTLS/Xray-core/releases/latest/download/Xray-linux-64.zip
  unzip -o -q "$TMPD/xray.zip" -d "$TMPD"
  install -m 755 "$TMPD/xray" /usr/local/bin/xray
  rm -rf "$TMPD"
fi

# Install ulang: backup config lama dulu. Client Xray dipulihkan dari
# accounts.txt setelah config baru (termasuk Reality) ditulis, jadi akun
# pelanggan yang masih aktif tidak hilang saat install ulang.
if [ -f /etc/xray/config.json ]; then
  cp -a /etc/xray/config.json "/etc/xray/config.json.bak-$(date '+%Y%m%d%H%M%S')"
  echo "Config Xray lama dibackup ke /etc/xray/config.json.bak-*"
fi

cat > /etc/xray/config.json <<'JSON'
{
  "log": {"access": "/var/log/xray/access.log", "error": "/var/log/xray/error.log", "loglevel": "warning"},
  "api": {"tag": "api", "services": ["HandlerService", "StatsService"]},
  "stats": {},
  "inbounds": [
    {"tag":"api","listen":"127.0.0.1","port":10000,"protocol":"dokodemo-door",
     "settings":{"address":"127.0.0.1"}},
    {"tag":"vmess-ws","listen":"127.0.0.1","port":10001,"protocol":"vmess",
     "settings":{"clients":[]},
     "streamSettings":{"network":"ws","wsSettings":{"path":"/vmess"}}},
    {"tag":"vless-ws","listen":"127.0.0.1","port":10002,"protocol":"vless",
     "settings":{"clients":[],"decryption":"none"},
     "streamSettings":{"network":"ws","wsSettings":{"path":"/vless"}}},
    {"tag":"trojan-ws","listen":"127.0.0.1","port":10003,"protocol":"trojan",
     "settings":{"clients":[]},
     "streamSettings":{"network":"ws","wsSettings":{"path":"/trojan-ws"}}},
    {"tag":"ss-ws","listen":"127.0.0.1","port":10004,"protocol":"shadowsocks",
     "settings":{"clients":[],"network":"tcp,udp"},
     "streamSettings":{"network":"ws","wsSettings":{"path":"/ss-ws"}}},
    {"tag":"vmess-grpc","listen":"127.0.0.1","port":10005,"protocol":"vmess",
     "settings":{"clients":[]},
     "streamSettings":{"network":"grpc","grpcSettings":{"serviceName":"vmess-grpc"}}},
    {"tag":"vless-grpc","listen":"127.0.0.1","port":10006,"protocol":"vless",
     "settings":{"clients":[],"decryption":"none"},
     "streamSettings":{"network":"grpc","grpcSettings":{"serviceName":"vless-grpc"}}},
    {"tag":"trojan-grpc","listen":"127.0.0.1","port":10007,"protocol":"trojan",
     "settings":{"clients":[]},
     "streamSettings":{"network":"grpc","grpcSettings":{"serviceName":"trojan-grpc"}}},
    {"tag":"ss-grpc","listen":"127.0.0.1","port":10008,"protocol":"shadowsocks",
     "settings":{"clients":[],"network":"tcp,udp"},
     "streamSettings":{"network":"grpc","grpcSettings":{"serviceName":"ss-grpc"}}}
  ],
  "outbounds": [{"protocol":"freedom","tag":"direct"},{"protocol":"loopback","tag":"api"}],
  "routing": {"rules": [{"type":"field","inboundTag":["api"],"outboundTag":"api"}]}
}
JSON

# ---------- VLESS Reality (port 2053, SNI www.microsoft.com) ----------
mkdir -p /etc/nathanfarizky
if [ ! -s /etc/nathanfarizky/reality.key ]; then
  KEYS=$(/usr/local/bin/xray x25519)
  echo "$KEYS" | awk -F': ' '/^PrivateKey/{print $2}' > /etc/nathanfarizky/reality.key
  echo "$KEYS" | awk -F': ' '/^Password/{print $2}' > /etc/nathanfarizky/reality.pub
  openssl rand -hex 4 > /etc/nathanfarizky/reality.sid
  chmod 600 /etc/nathanfarizky/reality.key
fi
python3 - <<'PYEOF'
import json
priv = open('/etc/nathanfarizky/reality.key').read().strip()
sid = open('/etc/nathanfarizky/reality.sid').read().strip()
with open('/etc/xray/config.json') as f: cfg = json.load(f)
cfg['inbounds'] = [ib for ib in cfg['inbounds'] if ib.get('tag') != 'vless-reality']
cfg['inbounds'].append({
  "tag": "vless-reality", "listen": "0.0.0.0", "port": 2053, "protocol": "vless",
  "settings": {"clients": [], "decryption": "none"},
  "streamSettings": {"network": "tcp", "security": "reality",
    "realitySettings": {"show": False, "dest": "www.microsoft.com:443",
      "xver": 0, "minClientVer": "1.8.0", "serverNames": ["www.microsoft.com"],
      "privateKey": priv, "shortIds": [sid]}},
  "sniffing": {"enabled": True, "destOverride": ["http", "tls", "quic"]}})
with open('/etc/xray/config.json', 'w') as f: json.dump(cfg, f, indent=2)
PYEOF

# Pulihkan client Xray dari accounts.txt (proto|user|secret|exp), hanya
# yang belum expired, ke WS+gRPC dan khusus VLESS juga Reality (flow vision).
python3 - /etc/nathanfarizky/accounts.txt /etc/xray/config.json <<'PYEOF' || \
  echo "PERINGATAN: pemulihan client Xray gagal. Config lama ada di /etc/xray/config.json.bak-*"
import datetime, json, sys
db_path, cfg_path = sys.argv[1:3]
today = datetime.date.today().isoformat()
with open(cfg_path) as f:
    cfg = json.load(f)
by_tag = {ib.get("tag"): ib for ib in cfg["inbounds"]}
restored = set()
try:
    lines = open(db_path).read().splitlines()
except FileNotFoundError:
    lines = []
for line in lines:
    parts = line.strip().split("|")
    if len(parts) != 4:
        continue
    proto, user, secret, exp = parts
    if proto not in ("vmess", "vless", "trojan", "ss") or not user or not secret:
        continue
    if exp and exp < today:
        continue
    if proto in ("vmess", "vless"):
        client = {"id": secret, "email": user, "level": 0}
    elif proto == "trojan":
        client = {"password": secret, "email": user, "level": 0}
    else:
        client = {"method": "aes-128-gcm", "password": secret,
                  "email": user, "level": 0}
    tags = [f"{proto}-ws", f"{proto}-grpc"]
    if proto == "vless":
        tags.append("vless-reality")
    for tag in tags:
        ib = by_tag.get(tag)
        if ib is None:
            continue
        c = dict(client)
        if tag == "vless-reality":
            c["flow"] = "xtls-rprx-vision"
        clients = ib["settings"].setdefault("clients", [])
        clients[:] = [x for x in clients if x.get("email") != user]
        clients.append(c)
    restored.add((proto, user))
with open(cfg_path, "w") as f:
    json.dump(cfg, f, indent=2)
print(f"Client Xray dipulihkan dari accounts.txt: {len(restored)} akun.")
PYEOF

cat > /etc/systemd/system/xray.service <<'UNIT'
[Unit]
Description=Xray Service - Nathanfarizky
After=network.target
[Service]
ExecStart=/usr/local/bin/xray run -config /etc/xray/config.json
Restart=on-failure
RestartSec=3
LimitNOFILE=1000000
[Install]
WantedBy=multi-user.target
UNIT

# ---------- Nginx (TLS internal 18443 + WS non-TLS internal 18080, di belakang HAProxy) ----------
# Port publik 8443/8080 dibebaskan untuk stunnel SSH SSL dan HAProxy proxy8080.
cat > /etc/nginx/sites-available/nathanfarizky <<NGINX
server {
    listen 127.0.0.1:18443 ssl http2;
    server_name $DOMAIN $SSHDOMAIN;
    ssl_certificate     /etc/xray/cert.pem;
    ssl_certificate_key /etc/xray/key.pem;
    ssl_protocols TLSv1.2 TLSv1.3;
    root /var/www/html;
    location / { return 200 "NATHANFARIZKY VPN SERVER\\n"; }
    location /ssh-ws { proxy_pass http://127.0.0.1:8880; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection "upgrade"; proxy_set_header Host \$host; }
    location /vmess     { proxy_pass http://127.0.0.1:10001; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection "upgrade"; proxy_set_header Host \$host; }
    location /vless     { proxy_pass http://127.0.0.1:10002; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection "upgrade"; proxy_set_header Host \$host; }
    location /trojan-ws { proxy_pass http://127.0.0.1:10003; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection "upgrade"; proxy_set_header Host \$host; }
    location /ss-ws     { proxy_pass http://127.0.0.1:10004; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection "upgrade"; proxy_set_header Host \$host; }
    location /vmess-grpc   { grpc_pass grpc://127.0.0.1:10005; }
    location /vless-grpc   { grpc_pass grpc://127.0.0.1:10006; }
    location /trojan-grpc  { grpc_pass grpc://127.0.0.1:10007; }
    location /ss-grpc      { grpc_pass grpc://127.0.0.1:10008; }
}
server {
    listen 127.0.0.1:18080;
    server_name $DOMAIN $SSHDOMAIN;
    root /var/www/html;
    # Validasi HTTP-01 perpanjangan Let's Encrypt (webroot acme.sh).
    # Harus sebelum location / yang mengembalikan teks tetap, kalau
    # tidak file challenge tidak pernah tersaji dan renewal gagal.
    location ^~ /.well-known/acme-challenge/ { root /var/www/html; default_type text/plain; try_files \$uri =404; }
    location / { return 200 "NATHANFARIZKY VPN SERVER\\n"; }
    location /ssh-ws { proxy_pass http://127.0.0.1:8880; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection "upgrade"; proxy_set_header Host \$host; }
    location /vmess     { proxy_pass http://127.0.0.1:10001; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection "upgrade"; proxy_set_header Host \$host; }
    location /vless     { proxy_pass http://127.0.0.1:10002; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection "upgrade"; proxy_set_header Host \$host; }
    location /trojan-ws { proxy_pass http://127.0.0.1:10003; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection "upgrade"; proxy_set_header Host \$host; }
    location /ss-ws     { proxy_pass http://127.0.0.1:10004; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection "upgrade"; proxy_set_header Host \$host; }
}
NGINX
ln -sf /etc/nginx/sites-available/nathanfarizky /etc/nginx/sites-enabled/nathanfarizky
rm -f /etc/nginx/sites-enabled/default
mkdir -p /var/www/html
echo "NATHANFARIZKY VPN SERVER" > /var/www/html/index.html
nginx -t

# ---------- HAProxy: arsitektur modern (pengganti sslh) ----------
# Port 443: HAProxy membaca ClientHello (SNI + ALPN) TANPA dekripsi
# (passthrough), lalu memilah:
#   SNI $SSHDOMAIN -> stunnel SSH SSL (127.0.0.1:4443)
#   ALPN h2        -> backend gRPC  (nginx TLS 18443, location /*-grpc)
#   ALPN http/1.1  -> backend WS    (nginx TLS 18443, location /vmess dll)
#   tanpa ALPN     -> backend WS (default)
# TLS tetap diterminasi di nginx dengan sertifikat /etc/xray/cert.pem.
# Port 80: HAProxy -> nginx non-TLS 18080 (WS tanpa TLS, /ssh-ws untuk SSH).
# Port 8080: HAProxy memilah CONNECT/proxy -> Squid, WebSocket -> nginx.
# SSH SSL stunnel: 443 (SNI khusus), 444, 445, 777, 8443; SSH biasa tetap 22.
cat > /etc/haproxy/haproxy.cfg <<HAP
global
    log /dev/log local0
    maxconn 4096
    user haproxy
    group haproxy
    daemon
defaults
    log global
    mode tcp
    option tcplog
    timeout connect 5s
    timeout client 1h
    timeout server 1h
frontend tls443
    bind *:443
    tcp-request inspect-delay 5s
    tcp-request content accept if { req.ssl_hello_type 1 }
    acl sni_ssh req.ssl_sni -i $SSHDOMAIN
    use_backend stunnel_ssh if sni_ssh
    acl alpn_h2 req.ssl_alpn -i h2
    acl alpn_h1 req.ssl_alpn -i http/1.1
    use_backend nginx_grpc if alpn_h2
    use_backend nginx_ws if alpn_h1
    default_backend nginx_ws
backend nginx_grpc
    server nginx1 127.0.0.1:18443 check
backend nginx_ws
    server nginx1 127.0.0.1:18443 check
frontend http80
    bind *:80
    default_backend nginx_http
backend nginx_http
    server nginx1 127.0.0.1:18080 check
backend stunnel_ssh
    server stunnel1 127.0.0.1:4443 check
frontend proxy8080
    bind *:8080
    mode http
    timeout client 1h
    acl is_connect method CONNECT
    acl is_proxy url_reg ^https?://
    use_backend squid_proxy if is_connect or is_proxy
    default_backend nginx_http8080
backend squid_proxy
    mode http
    server squid1 127.0.0.1:3128 check
backend nginx_http8080
    mode http
    server nginx1 127.0.0.1:18080 check
HAP
haproxy -c -f /etc/haproxy/haproxy.cfg

# ---------- stunnel: SSH over SSL 443(SNI)/444/445/777/8443 -> Dropbear 127.0.0.1:109 ----------
# (OpenVPN SSL opsional: pasang openvpn sendiri lalu tambah service
#  stunnel accept 1194 connect 127.0.0.1:1194-udp tidak didukung stunnel;
#  gunakan OpenVPN TCP. Lihat README.)
mkdir -p /etc/stunnel
cat > /etc/stunnel/nathanfarizky.conf <<STUN
cert = /etc/xray/cert.pem
key = /etc/xray/key.pem
[ssh-ssl]
accept = 445
connect = 127.0.0.1:109
[ssh-ssl-444]
accept = 444
connect = 127.0.0.1:109
[ssh-ssl-777]
accept = 777
connect = 127.0.0.1:109
[ssh-ssl-8443]
accept = 8443
connect = 127.0.0.1:109
[ssh-ssl-sni443]
accept = 127.0.0.1:4443
connect = 127.0.0.1:109
STUN

# ---------- Squid HTTP Proxy 3128/8000 (+8080 via HAProxy) ----------
# Dibatasi hanya CONNECT ke IP/domain VPS sendiri (bukan open proxy).
PUBLIC_IP="$(curl -fsS --max-time 10 https://api.ipify.org 2>/dev/null || hostname -I | awk '{print $1}')"
cat > /etc/squid/squid.conf <<SQUID
http_port 3128
http_port 8000
acl dst_vps dst $PUBLIC_IP/32
acl dst_domain dstdomain .${DOMAIN#*.}
acl ssh_ports port 22 80 109 143 443 444 445 777 8080 8443 8880
acl CONNECT method CONNECT
http_access allow CONNECT dst_vps ssh_ports
http_access allow CONNECT dst_domain ssh_ports
http_access deny all
cache deny all
forwarded_for off
via off
SQUID
if [ -f /etc/default/stunnel4 ]; then
  sed -i 's/^ENABLED=.*/ENABLED=1/' /etc/default/stunnel4 || true
fi

# ---------- Dropbear 109/143 ----------
if [ -f /etc/default/dropbear ]; then
  sed -i 's/^NO_START=.*/NO_START=0/' /etc/default/dropbear || true
  sed -i 's/^DROPBEAR_PORT=.*/DROPBEAR_PORT=109/' /etc/default/dropbear || true
  grep -q '^DROPBEAR_EXTRA_ARGS' /etc/default/dropbear \
    && sed -i 's|^DROPBEAR_EXTRA_ARGS=.*|DROPBEAR_EXTRA_ARGS="-p 143 -b /etc/nathanfarizky/banner.txt"|' /etc/default/dropbear \
    || echo 'DROPBEAR_EXTRA_ARGS="-p 143 -b /etc/nathanfarizky/banner.txt"' >> /etc/default/dropbear
fi

# Dropbear menolak user dengan shell /bin/false bila tidak terdaftar di /etc/shells
grep -qx /bin/false /etc/shells || echo /bin/false >> /etc/shells
grep -qx /usr/sbin/nologin /etc/shells || echo /usr/sbin/nologin >> /etc/shells

# ---------- Banner SSH (Server Message di HTTP Custom) ----------
# Dropbear: HTML berwarna + <br> (HTTP Custom merender HTML, membuang ANSI).
# OpenSSH: teks mengalir satu baris (banner polos).
cat > /etc/nathanfarizky/banner.txt <<'BANNERHTML'
<center><font color="#00FF00">==============================</font><br><font color="#00BFFF"><b>NATHANSTORE VPN PREMIUM</b></font><br><font color="#00FF00">==============================</font><br><font color="#FF4444">[X] NO BOKEP</font> <font color="#FF4444">[X] NO JUDOL</font><br><font color="#FFD700">[X] NO DDOS</font> <font color="#FFD700">[X] NO TORRENT</font><br><font color="#00FFFF">[X] NO HACKING</font><br><font color="#FF00FF"><b>Melanggar = Banned!</b></font><br><font color="#00FF00">------------------------------</font><br><font color="#FFFFFF"><b>MAU PREMIUM?</b></font><br><font color="#00FF00">wa.me/6281241188812</font><br><font color="#FFD700">SSH - Trojan - VMess - VLESS</font><br><font color="#00FF00">==============================</font></center>
BANNERHTML
cat > /etc/nathanfarizky/banner-plain.txt <<'BANNERPLAIN'
NATHANSTORE VPN PREMIUM | NO BOKEP | NO JUDOL | NO DDOS | NO TORRENT | NO HACKING | Melanggar = Banned! | MAU PREMIUM? wa.me/6281241188812 | SSH - Trojan - VMess - VLESS
BANNERPLAIN
if grep -q '^Banner ' /etc/ssh/sshd_config; then
  sed -i 's|^Banner .*|Banner /etc/nathanfarizky/banner-plain.txt|' /etc/ssh/sshd_config
else
  echo 'Banner /etc/nathanfarizky/banner-plain.txt' >> /etc/ssh/sshd_config
fi
sshd -t && systemctl restart ssh || true

# ---------- SSH WebSocket proxy (WS-ePRO) port 8880 -> Dropbear 127.0.0.1:109 ----------
cat > /usr/local/sbin/sshws.py <<'PY'
#!/usr/bin/env python3
import socket, threading
LISTEN = ("0.0.0.0", 8880)
TARGET = ("127.0.0.1", 109)
RESP = b"HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n\r\n"
def pipe(a, b):
    try:
        while True:
            d = a.recv(65536)
            if not d: break
            b.sendall(d)
    except OSError:
        pass
    finally:
        for s in (a, b):
            try: s.shutdown(socket.SHUT_RDWR)
            except OSError: pass
def handle(c):
    try:
        data = c.recv(65536)
        if b"Upgrade" in data or b"websocket" in data.lower():
            c.sendall(RESP)
        t = socket.create_connection(TARGET)
        threading.Thread(target=pipe, args=(c, t), daemon=True).start()
        pipe(t, c)
    except OSError:
        pass
    finally:
        c.close()
srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
srv.bind(LISTEN); srv.listen(128)
while True:
    conn, _ = srv.accept()
    threading.Thread(target=handle, args=(conn,), daemon=True).start()
PY
chmod +x /usr/local/sbin/sshws.py
cat > /etc/systemd/system/sshws.service <<'UNIT'
[Unit]
Description=SSH WebSocket Proxy - Nathanfarizky
After=network.target
[Service]
ExecStart=/usr/bin/python3 /usr/local/sbin/sshws.py
Restart=always
RestartSec=3
[Install]
WantedBy=multi-user.target
UNIT

# ---------- BadVPN udpgw 7100/7200/7300 (UDP gateway) ----------
# Build dari sumber resmi ambrop72/badvpn, hanya target udpgw.
if [ ! -x /usr/local/bin/badvpn-udpgw ] && command -v cmake >/dev/null; then
  TMPD=$(mktemp -d)
  if git clone --depth 1 https://github.com/ambrop72/badvpn.git "$TMPD/badvpn" >/dev/null 2>&1; then
    (cd "$TMPD/badvpn" && cmake -DBUILD_NOTHING_BY_DEFAULT=1 -DBUILD_UDPGW=1 . >/dev/null 2>&1 \
      && make -j"$(nproc)" >/dev/null 2>&1 \
      && install -m 755 udpgw/badvpn-udpgw /usr/local/bin/badvpn-udpgw) \
      || echo "PERINGATAN: build BadVPN gagal, udpgw dilewati (unit tetap dipasang)."
  else
    echo "PERINGATAN: unduh BadVPN gagal, udpgw dilewati (unit tetap dipasang)."
  fi
  rm -rf "$TMPD"
fi
cat > /etc/systemd/system/badvpn@.service <<'UNIT'
[Unit]
Description=BadVPN UDPGW port %i - Nathanfarizky
After=network.target
[Service]
ExecStart=/usr/local/bin/badvpn-udpgw --listen-addr 127.0.0.1:%i --max-clients 500
Restart=always
RestartSec=3
[Install]
WantedBy=multi-user.target
UNIT

# ---------- Cron: auto-delete akun expired + auto-restart harian ----------
cat > /usr/local/sbin/nathanfarizky-expire <<'EXPIRE'
#!/bin/bash
# Hapus akun yang exp-nya < hari ini, berdasarkan accounts.txt
# Format: proto|user|secret|YYYY-MM-DD
DB=/etc/nathanfarizky/accounts.txt
XCONF=/etc/xray/config.json
TODAY=$(date '+%Y-%m-%d')
[ -f "$DB" ] || exit 0
TMP=$(mktemp)
CHANGED=0
while IFS='|' read -r proto user secret exp; do
  [ -z "$proto" ] && continue
  if [ -n "$exp" ] && [[ "$exp" < "$TODAY" ]]; then
    if [ "$proto" = ssh ]; then
      userdel "$user" 2>/dev/null || true
    else
      python3 - "$proto" "$user" "$XCONF" <<'PYEOF'
import json, sys
proto, user, path = sys.argv[1:4]
tags = {f"{proto}-ws", f"{proto}-grpc"}
if proto == "vless": tags.add("vless-reality")
with open(path) as f: cfg = json.load(f)
for ib in cfg["inbounds"]:
    if ib.get("tag") in tags:
        ib["settings"]["clients"] = [c for c in ib["settings"].get("clients", []) if c.get("email") != user]
with open(path, "w") as f: json.dump(cfg, f, indent=2)
PYEOF
      # hapus live via API tanpa restart xray
      xray api rmu --server=127.0.0.1:10000 -tag="$proto-ws" "$user" >/dev/null 2>&1 || true
      xray api rmu --server=127.0.0.1:10000 -tag="$proto-grpc" "$user" >/dev/null 2>&1 || true
      if [ "$proto" = vless ]; then xray api rmu --server=127.0.0.1:10000 -tag="vless-reality" "$user" >/dev/null 2>&1 || true; fi
    fi
    echo "$(date '+%F %T') expired dihapus: $proto $user (exp $exp)" >> /var/log/nathanfarizky-expire.log
    CHANGED=1
  else
    echo "$proto|$user|$secret|$exp" >> "$TMP"
  fi
done < "$DB"
mv "$TMP" "$DB"; chmod 600 "$DB"
exit 0
EXPIRE
chmod +x /usr/local/sbin/nathanfarizky-expire
cat > /usr/local/sbin/nathanfarizky-restart <<'RESTART'
#!/bin/bash
# Auto-restart layanan harian (tanpa reboot VPS).
systemctl restart xray nginx haproxy sshws stunnel4 squid 2>/dev/null || true
systemctl restart dropbear 2>/dev/null || systemctl restart dropbear.socket 2>/dev/null || true
for p in 7100 7200 7300; do systemctl restart "badvpn@$p" 2>/dev/null || true; done
RESTART
chmod +x /usr/local/sbin/nathanfarizky-restart
cat > /etc/cron.d/nathanfarizky <<'CRON'
# Nathanfarizky: auto-delete akun expired + auto-restart layanan
5 0 * * * root /usr/local/sbin/nathanfarizky-expire >/dev/null 2>&1
0 4 * * * root /usr/local/sbin/nathanfarizky-restart >/dev/null 2>&1
CRON
chmod 644 /etc/cron.d/nathanfarizky

# ---------- Menu ----------
# Prioritas: menu.sh lokal di sebelah install.sh (install manual/clone).
# Bila tidak ada (install satu perintah dari GitHub raw), unduh dari
# $REPO_RAW/menu.sh, verifikasi syntax, baru pasang.
SCRIPT_DIR="$(cd "$(dirname "$0")" 2>/dev/null && pwd || echo .)"
if [ -f "$SCRIPT_DIR/menu.sh" ]; then
  bash -n "$SCRIPT_DIR/menu.sh"
  install -m 755 "$SCRIPT_DIR/menu.sh" /usr/local/sbin/menu
  echo "Menu terpasang dari file lokal: $SCRIPT_DIR/menu.sh"
elif [ -n "$REPO_RAW" ]; then
  TMPMENU=$(mktemp)
  echo "Mengunduh menu.sh dari $REPO_RAW/menu.sh ..."
  if curl -fsSL -o "$TMPMENU" "$REPO_RAW/menu.sh" && bash -n "$TMPMENU"; then
    install -m 755 "$TMPMENU" /usr/local/sbin/menu
    echo "Menu terpasang dari GitHub raw."
  else
    rm -f "$TMPMENU"
    echo "ERROR: gagal mengunduh atau memverifikasi menu.sh dari $REPO_RAW/menu.sh" >&2
    echo "Cek URL REPO_RAW dan koneksi internet VPS, lalu jalankan ulang installer." >&2
    exit 1
  fi
  rm -f "$TMPMENU"
else
  echo "ERROR: menu.sh tidak ditemukan di sebelah install.sh dan REPO_RAW masih kosong." >&2
  echo "Isi REPO_RAW di bagian atas install.sh dengan URL raw repo GitHub," >&2
  echo "atau jalankan installer dari folder hasil clone yang berisi menu.sh." >&2
  exit 1
fi

# ---------- Aktifkan layanan (tanpa reboot) ----------
systemctl daemon-reload
systemctl enable xray nginx haproxy dropbear sshws stunnel4 squid cron >/dev/null 2>&1 || true
systemctl restart xray nginx haproxy sshws
systemctl restart stunnel4 || true
systemctl restart squid || true
systemctl restart cron || true
if [ -x /usr/local/bin/badvpn-udpgw ]; then
  systemctl enable badvpn@7100 badvpn@7200 badvpn@7300 >/dev/null 2>&1 || true
  systemctl restart badvpn@7100 badvpn@7200 badvpn@7300 || true
fi
systemctl restart dropbear || systemctl restart dropbear.socket || true

echo ""
echo "=============================================="
echo "  INSTALASI SELESAI - NATHANFARIZKY VPN"
echo "  Domain    : $DOMAIN"
echo "  NS Domain : $NSDOMAIN"
echo "  Ketik 'menu' untuk membuka menu."
echo "  Lifetime, tanpa masa aktif."
echo "=============================================="
for s in xray nginx haproxy dropbear sshws stunnel4 squid badvpn@7100; do
  printf "  %-10s : %s\n" "$s" "$(systemctl is-active "$s" 2>/dev/null || echo unknown)"
done
