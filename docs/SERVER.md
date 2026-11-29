# Magnet Shift — Çevrimiçi Sıralama Sunucusu

**Adres:** https://api.novazlabstudio.com/magnetshift/v1/health. Stüdyonun ortak sunucusu: Aruba VPS, 188.213.171.84, Ubuntu 24.04. DNS Cloudflare'da (A kaydı `api`, yalnızca DNS).

**Kurulum ve servisler**
- Temel kurulum (PostgreSQL, Caddy, güvenlik duvarı, swap) Drone Strike'ın `setup.sh`'ı ile yapıldı.
- Magnet Shift kendi parçalarını ekler:

| Parça | Değer |
|---|---|
| systemd hizmeti | `magnetshift-api`, ikili `/opt/magnetshift/ms-api` |
| Kullanıcı | `msapi` |
| Ayarlar | `/etc/magnetshift/api.env` (imza anahtarı burada) |
| Veritabanı | `magnetshift` (yalnızca sunucu içinden) |
| Caddy | `/etc/caddy/games/magnetshift.caddy` (`/magnetshift/*` → 127.0.0.1:8090) |
| Yönetici ucu | 127.0.0.1:8091 (dışarı kapalı) |
| Gece yedeği | 04:40, `/var/backups/magnetshift/ms-*.dump` (14 gün) |

- SSH anahtarı `~/.ssh/hetzner_dronestrike`. Adı tarihsel; sunucu Aruba'da.

## Komutlar (Mac'te, proje kökünde)
    ./server/deploy/deploy.sh setup     # (bir kez) Magnet Shift parçalarını ekler; tekrar çalıştırmak zararsız
    ./server/deploy/deploy.sh release   # testler (TEST_DATABASE_URL varsa) + Linux derlemesi + yükleme + sağlık kontrolü
    ./server/deploy/deploy.sh keys      # scripts/OnlineKeys.gd (gitignored) — mağaza derlemesinden önce şart
    ./server/deploy/deploy.sh stats     # oyuncu/sonuç/şüpheli sayıları
    ./server/deploy/deploy.sh backup    # son gece yedeğini ~/MagnetShift-imza/sunucu_yedek'e indirir
    ./server/deploy/deploy.sh logs

Yerel testler:

    TEST_DATABASE_URL="postgres://postgres:$(cat ~/sdk/pg_test_pw)@127.0.0.1:54329/postgres" ~/sdk/go/bin/go test ./...

## Yönetim (sunucuda)
    curl -s localhost:8091/admin/stats
    curl -s localhost:8091/admin/suspicious                                  # son 7 günün şüpheli/reddedilen sonuçları
    curl -s -XPOST localhost:8091/admin/ban -d '{"name":"OyuncuAdı"}'         # yasakla + açık dönem puanlarını sil
    curl -s -XPOST localhost:8091/admin/unban -d '{"name":"OyuncuAdı"}'
    curl -s -XPOST localhost:8091/admin/reset_name -d '{"name":"KötüAd"}'    # Player-xxxxx yap
    # Oyuncu silme (gizlilik talebi): sudo -u postgres psql magnetshift -c "DELETE FROM players WHERE name='Ad'"

## API (oyun ↔ sunucu)
- **İmza:** POST gövdeleri `X-Sig = hex(HMAC-SHA256(anahtar, gövde))` taşır. Kimlik `Authorization: Bearer <token>`. Sunucu token'ın yalnızca SHA-256'sını saklar.
- **Uçlar:**

| Uç | İş |
|---|---|
| `POST /v1/register` | → token + otomatik ad `Player-12345` |
| `GET /v1/me` | profil |
| `POST /v1/name` | ad (3–16 karakter, küfür/rezerve filtresi, benzersiz, 60 sn bekleme) |
| `POST /v1/scores` | `{sid, board, value, duration, level, hero, played_at}`; yanıt counted / duplicate / rejected:… / banned |
| `GET /v1/board?board=&period=` | ilk 50 + oyuncunun kendi sırası + kalan süre + ödüller + önceki dönemin ilk 3'ü |
| `GET /v1/rewards`, `POST /v1/rewards/ack` | dönem ödülleri; oyun önce coin'i verir, sonra onaylar, çift verilmez |

- **Sıralamalar:**

| Sıralama | Değer | Dönemler |
|---|---|---|
| campaign | dönemde her level'in en iyi puanının toplamı (level puanı = 100 + 10×coin + 3 yıldızda 50; `level_best` tablosu) | gün/hafta/ay/çeyrek |
| dash | metre (en iyi) | gün/hafta/ay/çeyrek |
| vortex | puan (en iyi) | gün/hafta/ay/çeyrek |

Endless ve Daily için sıralama 2026-11-29'da kaldırıldı (kullanıcı: ekran çok karışıktı).

- **Dönemler** Türkiye saatiyle gece yarısı biter, hafta pazartesi başlar. Kapanış dakikada bir arka planda yapılır. Sıralamada en az 3 oyuncu varsa ilk 3'e coin ve rozet verilir (`RewardCoins`).
- **Sınırlar** `server/config.go`'da:
  - saatte 90 sonuç
  - en fazla 48 saat bekletilmiş sonuç
  - Dash ≤ 18 m/sn
  - Campaign: level 1–50, level puanı 100–700, süre ≥ 2 sn
  - Vortex ≤ 60.000 puan, tur 20–130 sn; 20.000 üstü şüpheli
- **Temizlik:** eski sonuç kayıtları 120 gün sonra silinir, günlük satırlar 45 gün sonra. Ödüller ve rozetler kalır.
