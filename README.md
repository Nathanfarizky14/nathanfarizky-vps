# NATHANFARIZKY VPN PREMIUM

Script VPS tunneling dengan **lisensi per IP VPS**: hanya IP yang
terdaftar di `whitelist.txt` yang bisa install dan membuka menu,
dengan masa aktif per IP (atau `lifetime` untuk pemilik).

![Tampilan Menu](menu.png)

## Fitur

- **SSH** lengkap: OpenSSH 22, Dropbear 109/143, SSH-SSL (stunnel)
  443/444/445/777/8443, SSH-WS 80/8080/8880, SSH-WSS 443,
  SSH via HTTP proxy Squid 3128/8000/8080, SlowDNS (dnstt)
- **Xray**: VMess, VLESS, Trojan, Shadowsocks — WebSocket + gRPC,
  TLS 443 dan non-TLS 80, plus **VLESS Reality** (port 2053,
  SNI www.microsoft.com, flow xtls-rprx-vision)
- **Menu berwarna** gaya autoscript premium, muncul otomatis saat
  login root; dashboard menampilkan nama lisensi, masa aktif,
  jumlah akun, dan status semua layanan
- **Tambah/hapus akun Xray tanpa restart** (live via Xray API),
  koneksi pelanggan tidak putus
- **Trial** 1/2/3 hari untuk SSH/VMess/VLESS/Trojan/SSWS,
  plus menu Hapus Trial
- **List akun** lengkap: username, password, tanggal exp, sisa hari
- **Speedtest** berwarna: ping, download, upload (Cloudflare)
- **Banner SSH** HTML berwarna (Server Message di HTTP Custom)
- BadVPN udpgw 7100/7200/7300, cron auto-expire + auto-restart
- Sertifikat Let's Encrypt otomatis via acme.sh

## Lisensi IP

Daftar IP ada di `whitelist.txt`, format:

```
IP|masa-aktif|nama
91.124.85.70|lifetime|NathanStore
1.2.3.4|2027-01-23|Pembeli A
```

- IP tidak terdaftar / masa aktif habis: installer menolak install
  dan menu terkunci, muncul kontak WhatsApp untuk beli/perpanjang
- Dashboard menu menampilkan nama lisensi dan sisa masa aktif
- Perpanjangan cukup ubah tanggal di `whitelist.txt`
  (terbaca paling lambat besoknya, cache lisensi 1 hari)

Beli lisensi: wa.me/6281241188812

## Syarat

- Ubuntu/Debian fresh, root, RAM ≥ 1 GB
- IP VPS sudah didaftarkan di `whitelist.txt`
- DNS (mis. Cloudflare), semua **DNS only** saat install:
  - `sgp01.domainmu.biz.id` → A ke IP VPS
  - `ssh.domainmu.biz.id` → A ke IP VPS (SSH-SSL 443 via SNI)
  - `ns.sgp01.domainmu.biz.id` → record **NS** ke
    `sgp01.domainmu.biz.id` (SlowDNS, bila mau dipakai)

## Install

Login root ke VPS, jalankan satu perintah:

```bash
curl -fsSL https://raw.githubusercontent.com/Nathanfarizky14/nathanfarizky-vps/main/install.sh | bash
```

Installer mengecek lisensi IP dulu, lalu menanyakan Domain dan
NS domain. Sisanya otomatis: Xray, nginx, HAProxy, stunnel, Squid,
Dropbear, SSH-WS proxy, BadVPN, banner, cron, menu, dan menu
otomatis muncul tiap login root. Installer tidak melakukan
apt upgrade, tidak upgrade kernel, dan tidak reboot otomatis.

## Menu

```
01 MENU SSH      07 SPEEDTEST
02 MENU VMESS    08 MENU UTILITY
03 MENU VLESS    09 REBOOT VPS
04 MENU TROJAN   10 CEK VPS
05 MENU SSWS     11 MENU SLOWDNS
06 MENU TRIAL    00 EXIT MENU
```

- Menu 01–05: tambah/hapus/list akun, hasil akun siap copy
  (format HTTP Custom + payload untuk SSH, link untuk Xray)
- Menu 06 Trial: pilih durasi 1/2/3 hari, lalu protokol
  (SSH/VMess/VLESS/Trojan/SSWS); ada Hapus Trial
- Menu 11 SlowDNS: aktifkan/nonaktifkan SlowDNS (dnstt),
  opsional. Pertama kali aktif otomatis membangun dnstt-server,
  membuat keypair, dan memasang service. UDP 53 → 5300,
  forward ke Dropbear 109. Public key dan NS domain tampil di menu

## Format HTTP Custom (akun SSH)

```
443 WSS : domain:443@user:pass   (centang SSL + Use Payload)
80 WS   : domain:80@user:pass    (centang Use Payload, tanpa SSL)
Payload : GET /ssh-ws HTTP/1.1[crlf]Host: domain[crlf]Upgrade: websocket[crlf]Connection: Upgrade[crlf][crlf]
```

## Arsitektur

```
443 -> HAProxy (SNI + ALPN, passthrough tanpa dekripsi)
  SNI ssh.*      -> stunnel 127.0.0.1:4443 -> Dropbear 109
  ALPN h2        -> nginx TLS 127.0.0.1:18443 -> Xray gRPC
  ALPN http/1.1  -> nginx TLS 127.0.0.1:18443 -> Xray WS / SSH-WSS
80  -> HAProxy -> nginx 127.0.0.1:18080 -> Xray WS / SSH-WS
8080 -> HAProxy: CONNECT -> Squid 3128, lainnya -> nginx HTTP
UDP 53 -> iptables REDIRECT 5300 -> dnstt (SlowDNS) -> Dropbear 109
```

Xray di 127.0.0.1:10001–10008, API di 127.0.0.1:10000
(localhost saja) untuk tambah/hapus akun live tanpa restart.

## Catatan

- Data akun: `/etc/nathanfarizky/accounts.txt`
  (format `proto|user|secret|YYYY-MM-DD`)
- Cron: 00.05 hapus akun expired, 04.00 restart layanan,
  perpanjangan sertifikat acme.sh 03.17
- Saat install, record domain harus DNS only agar validasi
  Let's Encrypt berhasil; bila gagal, fallback self-signed dan
  client perlu `skip-cert-verify: true`
- Backup dulu sebelum install di VPS yang sudah berjalan;
  installer menimpa konfigurasi nginx/haproxy/xray yang ada
- OpenVPN dan Hysteria2/TUIC belum dipasang; core tetap Xray
