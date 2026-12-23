# NATHANFARIZKY VPN PREMIUM

Script VPS tunneling **lifetime**: tanpa masa aktif script, tanpa lisensi,
tanpa whitelist IP. Ditulis dari nol (clean-room), tampilan menu mengikuti
pola umum script tunneling komunitas.

## Syarat
- Ubuntu 20.04 (fresh), root, RAM ≥ 1 GB
- Domain sudah diarahkan ke IP VPS (mis. lewat Cloudflare):
  - `sgp01.domainmu.biz.id` → IP VPS, **DNS only** (direct)
  - `*.sgp01.domainmu.biz.id` → IP VPS, **Proxied**
  - `ns.sgp01.domainmu.biz.id` → IP VPS, **DNS only** (SlowDNS)

## Install

### Satu perintah dari GitHub (setelah repo dibuat)
Login root ke VPS, lalu jalankan satu perintah ini
(ganti `https://raw.githubusercontent.com/Nathanfarizky14/nathanfarizky-vps/main` dengan URL raw repo, contoh
`https://raw.githubusercontent.com/USERNAME/nathanfarizky-vps/main`):

```bash
curl -fsSL https://raw.githubusercontent.com/Nathanfarizky14/nathanfarizky-vps/main/install.sh | bash
# isi Domain dan NS domain saat ditanya
```

Installer akan mengunduh `menu.sh` otomatis dari `$REPO_RAW`
(variabel di bagian atas `install.sh`, diisi URL raw repo yang sama),
memverifikasi syntax-nya (`bash -n`), lalu memasangnya ke
`/usr/local/sbin/menu`. Setelah selesai ketik `menu`.

### Manual (clone)
```bash
git clone https://github.com/USERNAME/nathanfarizky-vps.git
cd nathanfarizky-vps
bash install.sh
# isi Domain dan NS domain saat ditanya
# menu.sh lokal di sebelah install.sh dipakai langsung
```
Installer terbuka dan bisa dibaca. Ia **tidak** melakukan apt upgrade /
dist-upgrade, tidak upgrade kernel, tidak reboot otomatis, dan tidak
mengubah root login / konfigurasi sshd.

Yang dipasang:
- Xray: VMess `/vmess`, VLESS `/vless`, Trojan `/trojan-ws`,
  Shadowsocks `/ss-ws` (WebSocket) + gRPC `vmess-grpc`, `vless-grpc`,
  `trojan-grpc`, `ss-grpc`
- Nginx TLS (8443 di belakang HAProxy) + non-TLS 8080, reverse proxy WS/gRPC
- HAProxy 443 memilah ALPN h2 (gRPC) vs http/1.1 (WS), port 80 → nginx 8080
- Dropbear 109/143, SSH WebSocket proxy (WS-ePRO) 8880 → SSH 22, stunnel SSH-SSL 445
- BadVPN udpgw 7100/7200/7300, cron auto-expire + auto-restart
- Sertifikat Let's Encrypt via acme.sh (fallback self-signed 10 tahun)
- Menu ke `/usr/local/sbin/menu`, data akun `/etc/nathanfarizky/accounts.txt`

## Pakai
Menu muncul otomatis setiap root login interaktif ke VPS
(keluar menu dengan `00` untuk kembali ke prompt shell).
Manual juga bisa:
```bash
menu
```
Menu: 01 SSH, 02 VMess, 03 VLESS, 04 Trojan, 05 SSWS, 06 Trial,
07 Speedtest, 08 Utility, 09 Reboot VPS, 10 Cek VPS, 11 SlowDNS, 00 Exit.
Tambah akun Xray langsung mengedit `/etc/xray/config.json` dan restart Xray;
hasil akun dicetak siap copy termasuk link vmess/vless/trojan/ss.
Masa aktif yang diatur hanya masa aktif **akun pelanggan**, bukan script-nya.

## Catatan jujur
- SlowDNS: menu info saja (placeholder), server SlowDNS belum dipasang.
- Speedtest memakai `speedtest-cli` bila terpasang; bila tidak, fallback ping.
- Sertifikat origin self-signed: client pakai `skip-cert-verify: true`
  bila SNI tidak sama dengan domain, atau pasang sertifikat asli di
  `/etc/xray/cert.pem` + `/etc/xray/key.pem` lalu restart nginx.
- Backup sebelum install di VPS yang sudah berjalan; installer menimpa
  konfigurasi nginx/haproxy/xray yang ada.

## Arsitektur modern (pengganti sslh)

```
Koneksi masuk 443 -> HAProxy (membaca SNI + ALPN dari ClientHello,
                     passthrough tanpa dekripsi)
  ALPN h2        -> nginx TLS 127.0.0.1:8443 -> Xray gRPC
                    (vmess-grpc / vless-grpc / trojan-grpc / ss-grpc)
  ALPN http/1.1  -> nginx TLS 127.0.0.1:8443 -> Xray WebSocket
                    (path /vmess /vless /trojan-ws /ss-ws)
  tanpa ALPN     -> backend WS (default)
Koneksi masuk 80  -> HAProxy -> nginx 127.0.0.1:8080 -> Xray WS non-TLS
SSH SSL 445       -> stunnel -> OpenSSH 127.0.0.1:22
SSH WS 8880       -> sshws proxy -> OpenSSH 22 ; Dropbear 109/143
BadVPN udpgw      -> 127.0.0.1:7100 / 7200 / 7300 (UDP gateway)
```

TLS diterminasi di nginx. HAProxy hanya memilah berdasarkan ALPN,
jadi satu port 443 melayani gRPC dan WebSocket sekaligus tanpa sslh.

## SSL otomatis (Let's Encrypt)
Installer menjalankan acme.sh mode standalone untuk domain VPS.
**Saat instalasi, record domain di Cloudflare harus DNS only**
(awan abu-abu, proxy mati) supaya validasi HTTP-01 sampai ke VPS;
setelah sertifikat terbit, record wildcard/bug boleh Proxied lagi.
Perpanjangan otomatis via cron acme.sh (03.17 harian, reload nginx).
Bila penerbitan gagal (DNS masih Proxied, port 80 tertutup), installer
jatuh ke sertifikat self-signed 10 tahun dan memberi peringatan;
client lalu perlu `skip-cert-verify: true`.

## BadVPN & cron
- BadVPN udpgw dibangun dari sumber resmi ambrop72/badvpn (target
  udpgw saja), service systemd `badvpn@7100`, `badvpn@7200`,
  `badvpn@7300`. Bila build/unduh gagal, unit tetap dipasang dan
  installer memberi peringatan (jujur: udpgw tidak jalan sampai
  binary ada di `/usr/local/bin/badvpn-udpgw`).
- Cron `/etc/cron.d/nathanfarizky`: 00.05 auto-delete akun expired
  (dari `accounts.txt`, termasuk user SSH dan client Xray),
  04.00 auto-restart layanan (tanpa reboot VPS).

## Opsional / belum dipasang
- OpenVPN: belum dipasang. SSH SSL sudah via stunnel 445; untuk
  OpenVPN TCP, pasang openvpn sendiri lalu arahkan stunnel/service
  terpisah ke port-nya.
- SlowDNS: menu info saja (placeholder), server belum dipasang.
- Hysteria2/TUIC/Sing-box: belum; core tetap Xray.
