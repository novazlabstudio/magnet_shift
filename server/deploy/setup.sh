#!/usr/bin/env bash
# Magnet Shift sıralama sunucusu — kurulum (Ubuntu 24.04, root). Stüdyonun ORTAK sunucusuna eklenir:
# temel kurulum (PostgreSQL, Caddy, güvenlik duvarı, swap) Drone Strike'ın setup.sh'ı ile zaten yapıldı.
# Bu betik yalnızca Magnet Shift'e ait parçaları ekler, diğer oyunlara ve ortak Caddyfile'a dokunmaz:
#   - "msapi" sistem kullanıcısı, "magnetshift" veritabanı (yalnızca sunucu içinden)
#   - systemd hizmeti "magnetshift-api" (127.0.0.1:8090 API, 127.0.0.1:8091 yönetici)
#   - /etc/caddy/games/magnetshift.caddy: https://<alan adı>/magnetshift/ → 127.0.0.1:8090
#   - her gece veritabanı yedeği (14 gün saklanır)
# Mac'ten: ./server/deploy/deploy.sh setup    — tekrar çalıştırmak zararsızdır (imza anahtarı değişmez).
set -euo pipefail
command -v caddy >/dev/null || { echo "HATA: Caddy yok — önce ortak temel kurulum gerekli" >&2; exit 1; }
command -v psql >/dev/null || { echo "HATA: PostgreSQL yok — önce ortak temel kurulum gerekli" >&2; exit 1; }
[ -f /etc/caddy/Caddyfile ] && grep -q 'import /etc/caddy/games/\*.caddy' /etc/caddy/Caddyfile || { echo "HATA: ortak Caddyfile oyun parçalarını içe aktarmıyor" >&2; exit 1; }

echo "== Kullanıcı ve veritabanı"
id msapi >/dev/null 2>&1 || useradd --system --home /opt/magnetshift --shell /usr/sbin/nologin msapi
mkdir -p /opt/magnetshift /etc/magnetshift /var/backups/magnetshift
chown msapi:msapi /opt/magnetshift
chown postgres:postgres /var/backups/magnetshift
chmod 700 /var/backups/magnetshift
sudo -u postgres psql -tAc "SELECT 1 FROM pg_roles WHERE rolname='msapi'" | grep -q 1 || sudo -u postgres createuser msapi
sudo -u postgres psql -tAc "SELECT 1 FROM pg_database WHERE datname='magnetshift'" | grep -q 1 || sudo -u postgres createdb -O msapi magnetshift

echo "== Ayarlar"
if [ ! -f /etc/magnetshift/api.env ]; then
  KEY=$(head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n')
  install -m 600 /dev/null /etc/magnetshift/api.env
  cat > /etc/magnetshift/api.env <<EOT
DATABASE_URL=postgres:///magnetshift?host=/var/run/postgresql&user=msapi
LISTEN=127.0.0.1:8090
ADMIN_LISTEN=127.0.0.1:8091
TRUST_PROXY=1
SIGNING_KEY=$KEY
EOT
fi
chown root:msapi /etc/magnetshift/api.env
chmod 640 /etc/magnetshift/api.env

cat > /etc/systemd/system/magnetshift-api.service <<'EOT'
[Unit]
Description=Magnet Shift siralama sunucusu
After=network-online.target postgresql.service
Wants=network-online.target

[Service]
User=msapi
Group=msapi
EnvironmentFile=/etc/magnetshift/api.env
ExecStart=/opt/magnetshift/ms-api
Restart=always
RestartSec=3
NoNewPrivileges=true
ProtectSystem=strict
ProtectHome=true
PrivateTmp=true
ReadWritePaths=/opt/magnetshift

[Install]
WantedBy=multi-user.target
EOT

echo "== Caddy (yalnızca Magnet Shift parçası)"
umask 022
cat > /etc/caddy/games/magnetshift.caddy <<'EOT'
handle_path /magnetshift/* {
	reverse_proxy 127.0.0.1:8090
}
EOT
chmod 644 /etc/caddy/games/magnetshift.caddy

echo "== Gece yedeği"
cat > /usr/local/bin/magnetshift-backup <<'EOT'
#!/bin/sh
# Her gece: Magnet Shift veritabanı tek dosyaya (pg_dump, sıkıştırılmış). 14 günden eskiler silinir.
set -e
F=/var/backups/magnetshift/ms-$(date +%Y%m%d-%H%M).dump
pg_dump -Fc magnetshift > "$F.tmp" && mv "$F.tmp" "$F"
find /var/backups/magnetshift -name 'ms-*.dump' -mtime +14 -delete
EOT
chmod 755 /usr/local/bin/magnetshift-backup
echo "40 4 * * * postgres /usr/local/bin/magnetshift-backup" > /etc/cron.d/magnetshift-backup

systemctl daemon-reload
systemctl enable magnetshift-api >/dev/null
caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile >/dev/null
systemctl reload caddy
echo "== Kurulum tamam. Sıradaki: ./server/deploy/deploy.sh release"
