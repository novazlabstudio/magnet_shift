#!/usr/bin/env bash
# Mac'ten Magnet Shift sunucu işlemleri (stüdyo ortak sunucusu, Aruba VPS). Alan adı: MS_DOMAIN (varsayılan
# api.novazlabstudio.com); SSH adresi: MS_HOST (varsayılan alan adı). Oyun yolu: https://<alan adı>/magnetshift/
# SSH anahtarı ~/.ssh/hetzner_dronestrike (adı tarihsel; sunucu Aruba).
#   ./server/deploy/deploy.sh setup     # Magnet Shift parçalarını sunucuya ekler (setup.sh)
#   ./server/deploy/deploy.sh release   # testler + Linux derlemesi + yükleme + yeniden başlatma + sağlık kontrolü
#   ./server/deploy/deploy.sh keys      # oyunun scripts/OnlineKeys.gd dosyasını yazar (anahtar ekrana basılmaz)
#   ./server/deploy/deploy.sh stats     # yönetici özeti
#   ./server/deploy/deploy.sh backup    # son gece yedeğini Mac'e indirir (~/MagnetShift-imza/sunucu_yedek)
#   ./server/deploy/deploy.sh logs      # son 100 satır sunucu kaydı
set -euo pipefail
cd "$(dirname "$0")/../.."
DOMAIN="${MS_DOMAIN:-api.novazlabstudio.com}"
HOST="${MS_HOST:-$DOMAIN}"
BASE="https://$DOMAIN/magnetshift"
KEY="$HOME/.ssh/hetzner_dronestrike"
SSH="ssh -i $KEY -o IdentitiesOnly=yes root@$HOST"
SCP="scp -i $KEY -o IdentitiesOnly=yes"
export PATH="$HOME/sdk/go/bin:$PATH" GOPATH="$HOME/sdk/gopath" GOTOOLCHAIN=local GOFLAGS=-mod=mod

case "${1:-}" in
setup)
  $SCP server/deploy/setup.sh "root@$HOST:/root/ms-setup.sh"
  $SSH "bash /root/ms-setup.sh"
  ;;
release)
  if [ -n "${TEST_DATABASE_URL:-}" ]; then (cd server && go test -count=1 ./...); else echo "(TEST_DATABASE_URL yok: veritabanı testleri atlandı)"; fi
  case "$($SSH uname -m)" in aarch64|arm64) ARCH=arm64 ;; *) ARCH=amd64 ;; esac
  echo "Sunucu işlemcisi: $ARCH"
  OUT="$(mktemp -d)/ms-api-linux"
  (cd server && go vet ./... && CGO_ENABLED=0 GOOS=linux GOARCH=$ARCH go build -trimpath -ldflags "-s -w" -o "$OUT" .)
  $SCP "$OUT" "root@$HOST:/opt/magnetshift/ms-api.new"
  $SSH 'set -e; cd /opt/magnetshift; [ -f ms-api ] && cp ms-api ms-api.prev; mv ms-api.new ms-api; chmod 755 ms-api; chown msapi:msapi ms-api; systemctl restart magnetshift-api; sleep 2; systemctl is-active magnetshift-api'
  rm -f "$OUT"
  curl -fsS "$BASE/v1/health" && echo " ← sağlık kontrolü"
  ;;
keys)
  F=scripts/OnlineKeys.gd
  umask 077
  K=$($SSH "grep '^SIGNING_KEY=' /etc/magnetshift/api.env | cut -d= -f2")
  [ ${#K} -ge 32 ] || { echo "HATA: imza anahtarı okunamadı" >&2; exit 1; }
  printf '# Çevrimiçi sıralama — GİT'"'"'E GİRMEZ (.gitignore). Örnek: OnlineKeys.example.gd\nconst API_BASE := "%s"\nconst SIGNING_KEY := "%s"\n' "$BASE" "$K" > "$F"
  echo "$F yazıldı (anahtar ekrana basılmadı)"
  ;;
stats)
  $SSH "curl -s 127.0.0.1:8091/admin/stats"; echo
  ;;
backup)
  D="$HOME/MagnetShift-imza/sunucu_yedek"; mkdir -p "$D"; chmod 700 "$D"
  LAST=$($SSH "ls -1t /var/backups/magnetshift/ms-*.dump | head -1")
  $SCP "root@$HOST:$LAST" "$D/" && echo "İndirildi: $D/$(basename "$LAST")"
  ;;
logs)
  $SSH "journalctl -u magnetshift-api -n 100 --no-pager"
  ;;
*)
  sed -n 2,10p "$0"; exit 1
  ;;
esac
