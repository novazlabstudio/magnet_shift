# Magnet Shift — Durum ve Devam Notu

Son güncelleme: 2026-11-28 (Mac oturumu)

Bu dosya başka bir bilgisayarda devam edecek Claude oturumu için yazıldı. Önce bunu, sonra teknik kurallar için [CLAUDE.md](CLAUDE.md)'yi oku. Kullanıcıyla Türkçe konuş; oyun içi metinler her zaman İngilizce.

## 2026-11-28 — 1.4.0 (code 9) geliştirmesi: kendi sıralama sunucumuz + ARCADE (2 yan mod)
- **Sunucu** `server/` (Go, Gök Akını'nın sunucusundan uyarlandı), stüdyonun ortak Aruba VPS'inde (188.213.171.84) ayrı servis: `magnetshift-api` (127.0.0.1:8090, yönetici 8091), veritabanı `magnetshift`, Caddy parçası `/etc/caddy/games/magnetshift.caddy` → **https://api.novazlabstudio.com/magnetshift/** (CANLI, 2026-11-28). Gece yedeği 04:40 (`/var/backups/magnetshift`, 14 gün). Komutlar: `./server/deploy/deploy.sh setup|release|keys|stats|backup|logs`. Testler: `TEST_DATABASE_URL="postgres://postgres:$(cat ~/sdk/pg_test_pw)@127.0.0.1:54329/postgres"` (yerel PG ~/sdk). Ayrıntı `docs/SERVER.md`.
- Sıralamalar: ENDLESS (bölüm), DASH (metre), VORTEX (puan) günlük/haftalık/aylık/çeyreklik; DAILY (Daily Challenge süresi) yalnızca günlük. Dönemler Türkiye saatiyle gece yarısı; Daily Challenge günü de artık UTC+3 (eskiden Play Games için UTC-7). Dönem bitince her sıralamanın ilk 3'üne coin (gün 40/25/15 … çeyrek 800/500/300) + altın/gümüş/bronz rozet; en az 3 oyuncu şartı.
- Oyun: `Online` autoload (kuyruk, tekrar deneme, ödül onayı), `OnlineBoard` (BOARD butonu; sekmeler + dönemler + "YOU" satırı + dünkü şampiyonlar; RUNS sekmesi eski yerel tablo), `NameDialog` (ilk açılışta ücretsiz ad; sonra ödüllü reklamla). Anahtar `scripts/OnlineKeys.gd` gitignored — `deploy.sh keys` yazar; `build_aab.sh` anahtarsız derlemeyi reddeder. Play Games sıralama butonları kaldırıldı (başarımlar duruyor).
- **ARCADE** (menüde ENDLESS/DAILY yanında, Level 1 bitince açılır, ilk açılışta NEW): her mod günde 2 ücretsiz, sonra her oyun 1 ödüllü reklam (`Progress.arcade_*`, `ArcadeKit`).
  - ⚡ **Polarity Dash** (`scripts/arcade/PolarityDash.gd`): yatay sonsuz koşu; dokun → kutup değişir, kahraman kendi renginin rayına (üst kırmızı / alt mavi) çekilir; kıvılcımlı bloklar, renk kapıları, coin. Bir kez reklamla devam.
  - 🌀 **Magnet Vortex** (`scripts/arcade/MagnetVortex.gd`): 60 sn; mıknatısı sürükle, hurdayı topla, girdaba at (yük çarpanı ×4'e kadar); bombalar yapışınca fitil yanar — bırakıp at; saat +5 sn (en çok +20).
  - Ortak arayüz `ArcadeHUD` (duraklat, sonuç, PLAY AGAIN/RANK/MENU). Yeni sesler `tools/gen_sfx_arcade.py` (flip, coin, boom, crush, gate). 2 yeni ödül: dash500, vortex1000 (Play Games'te karşılığı yok).
- Test düzeneği senaryoları: board, dash (otopilot), vortex (otopilot), arcade, live (canlı sunucuya uçtan uca; `MS_KEYS=~/magnet_shift/scripts/OnlineKeys.gd`). Canlı deneme oyuncusu silindi; canlı DB boş.
- 2026-11-29: telefonda ARCADE siyah ekran/çalışmayan butonlar düzeltildi (LevelTransition perdesi yeni sahnede kalkmıyordu); yeni bomba çizimi (`BombArt`), resimli HOW TO PLAY (`HowTo`, `HowToArt`). **AAB hazır: `~/Desktop/MagnetShift_1.4.0_code9.aab`** (imza + 16 KB doğrulandı, izinler 1.3.0 ile aynı, OnlineKeys içinde). Sürüm notları `docs/RELEASE_NOTES_1.4.0.md`.
- 2026-11-29 (2): gizlilik politikası yayınlandı (push). ARCADE ana sayfada iki büyük buton (panel kaldırıldı); hak kuralı iki oyun ortak: günde 2 ücretsiz, 1 reklam = 3 oyun (reklam hakları kalıcı). Mod müzikleri `audio/arcade_dash.mp3`, `audio/arcade_vortex.mp3` (kullanıcının indirdiği parçalar, sessiz bir noktada ~2 dk'da kesilip 96 kbps; APK +2,8 MB). Kullanıcı AAB yüklemeyi erteledi: önce sıralama ekranı sadeleştirilecek. Canlı DB'deki "duva" test oyuncusu kullanıcının isteğiyle kalıyor.
- 2026-11-29 (3): sıralama sadeleşti: yalnızca CAMPAIGN (normal oyun; dönemde level başına en iyi puan toplamı), DASH, VORTEX × TODAY/WEEK/MONTH/SEASON; satırlar sıra·ad·skor. Endless/Daily sıralaması kaldırıldı. Ad değiştirme ⚙ SETTINGS'e taşındı (SOUND butonunun yerine; içinde ses, ad, gizlilik linki, sürüm). Sunucu şema 2 canlıda.
- 2026-11-30: yeni uygulama ikonu (kaynak `tools/icon/icon.html`, `tools/icon/render.sh` → `icons/`; Play Store için 512/1024 `~/Desktop/MagnetShift_Store_1.4.0/`). Dönem sonu sonuç penceresi (`ResultsPopup`, sunucu `/v1/results` + ack, şema 3 canlıda). AAB yeniden derlendi (`~/Desktop/MagnetShift_1.4.0_code9.aab`, 40 MB). **Play Console'da mağaza ikonunu da (512) güncellemeyi unutma.**
- **2026-11-30: 1.4.0 (code 9) YAYINDA.** Aynı incelemede: yeni mağaza ikonu, yeni tanıtım görseli, açıklamaya ARCADE + LEADERBOARDS paragrafı, Data safety (Name: isteğe bağlı/App functionality; Other actions: zorunlu/App functionality + Fraud prevention). İlk gün: 7 oyuncu, 27 skor, hata yok. Sıradaki code 10.
- 2026-12-01: **1.4.1 (code 10) Türkçe dil desteği** hazırlandı: `Lang` + `scripts/lang_tr.gd` (~380 metin), Ayarlar → DİL (ENGLISH/TÜRKÇE), yeni kurulumda telefon dili, eskiler İngilizce. Font Orbitron'a ğĞşŞİ eklenerek "Magnet Display" (OFL, `fonts/OFL.txt`). Tanıtım videosu `~/Desktop/MagnetShift_Store_1.4.0/MagnetShift_Vortex_Short_15s.mp4`.
- **Sıradaki işler:** (1) mağaza sayfası 9 dil çeviri + yeni ekran görüntüleri (ARCADE ve sıralamayı gösteren); (2) ikon/ekran görüntüsü A/B testleri (Store listing experiments); (3) 1–2 hafta GA verisiyle zorluk ayarı; (4) sunucu haftalık yedek indirme (`deploy.sh backup`).
- **Mağaza öncesi yapılacaklar:** gizlilik politikası güncellemesi `~/magnet_shift_policy` (yerelde commit'li, push KULLANICI ONAYIYLA), Data safety: Personal info → Name (kullanıcı adı, isteğe bağlı), App activity → Other user-generated content/App interactions (skorlar) — App functionality; mağaza metnine ARCADE + sıralama. Telefonda test.

## 2026-11-06 — 1.1.0 (code 4) geliştirmeleri (Mac oturumu)
1. **Ölüm animasyonu yeniden tasarlandı:** eski "iki dikdörtgen" + kare parçacıklar kaldırıldı. Lazer: elektrik arkları, mavi titreşim, kömürleşme, alev, kül; bekçi: darbe, savrulma, sersemleme yıldızları, dişli parçaları. Kamera kahramana yakınlaşır, sarsılır, vinyet; "Ahh!" + zap/darbe sesi senkron (sesler `tools/gen_sfx.py` ile sentezlendi).
2. **6. kahraman POLARIS** (at nalı mıknatıs omuzlar, pusula göğüs, süzülen gövde) 3 reklamla açılıyor; menü 4+2 düzen; reklam kilidi genelleştirildi (Blaze ilerlemesi korunur).
3. **Arka planlar:** binalar kaldırıldı; 8 tema, parallax katmanlar, parçacıklar, level başına farklı yerleşim; pişirme ile eskisinden daha az çizim çağrısı.
4. **Çıkış kapısı:** kamera odağı, spiral çekilme, ışık sütunu, patlama + başarı zili; yeni level'de "LEVEL N / TEMA" başlığı ve ışınlanma.
5. **BOARD hatası:** kök neden kaydın yalnızca game over/Level 50'de yazılmasıydı. Artık her koşu tek satır, her level bitişinde güncelleniyor; eski kayıtlar taşındı.
- Masaüstünde (Godot 4.6.3, 480x854 / 480x1040) test edildi: 50 level hatasız açılıyor, akışlar (level geçişi, retry, game over, board, Polaris kilidi) çalışıyor. **Telefonda henüz denenmedi**; sesler sentetik, cihazda dinlenmeli.
- 1.1.0 (code 4) 2026-11-06'da **bu Mac'ten** derlenip Production'a gönderildi (isim/açıklamalar/7 ekran görüntüsü aynı incelemede). Managed publishing kapalı: onaylanınca kendiliğinden yayına girer. Sonraki yükleme `version/code=5` olmalı.

## 2026-11-21 — 1.3.0 (code 8) incelemede; Play Games yayınlandı
- Play Games Services kuruldu: Cloud projesi `magnet-shift`, Play Games Project/APP_ID `1001577090011`, OAuth consent (External, In production, scopes games/games_lite/drive.appdata). Android credential'lar: Classical (`27:12:D1:6C:…:81:B1`), Post-quantum (`AA:EA:E0:4C:…:17:27`), Debug/test APK (`8E:97:B8:20:…:AA:0C`). App signing ayarları artık **Protected with Play → Play Store protection → Protect app signing key** altında.
- 4 sıralama + 21 başarım oluşturuldu, kimlikler `scripts/PlayGamesIds.gd`'de; Play Games **yayınlandı** (2026-11-21).
- Data safety: Personal info → User IDs eklendi (collected, isteğe bağlı, App functionality). Gizlilik politikası push edildi.
- 1.3.0 (code 8) Production full rollout olarak incelemeye gönderildi (1.2.1 code 7 18 Kasım'da yayına girmişti). `v1.3` main'e birleşti ve push edildi. Sıradaki code 9.
- Bekleyen: onay gelince mağaza sayfası (10 dil, yeni ekran görüntüleri, video linki — kullanıcı YouTube'a yükleyecek), sonra Store listing experiments (önce ekran görüntüsü A/B, sonra ikon). Telefonda Play Games/bildirim testi yapılmadı.

## 2026-11-20 — 1.3.0 (code 8) hazırlandı — dal `v1.3` (main'e henüz birleşmedi, push yok)
Gap analizi sonrası büyük güncelleme. Hepsi sunucusuz ve ücretsiz.
- **Ekonomi:** cüzdan (`Progress.wallet()`, toplanan her coin girer; ilk açılışta eski `coins_total` hediye). Mağaza (üst çubukta SHOP): 8 iz (`Progress.TRAILS`, `TrailFX.gd`) + reklamlı kahramanlar 350 coin (`HeroManager.unlock_with_coins`). Game over'da 150 coin ile devam.
- **Geri dönüş:** 7 günlük ödül takvimi (`Progress.daily_reward_state/claim_daily_reward`, x2 reklam, 7. gün GOLDEN iz), seri bonusu 3/7/14/30 gün. Yerel bildirimler (`Notifier.gd`, Level 3 bitince izin sorulur; arka plana geçince +1/+3/+7 gün hatırlatma).
- **Modlar:** `RunMode.gd` + `scenes/Endless.tscn`. Endless Climb (3 can, stage zorlaşır) ve Daily Challenge (tarih tohumlu, herkes aynı level, süre yarışı, ilk bitiriş +40 coin). Level'ler el yapımı 50 level'in aynalanmış remix'i (çözülebilirlik korunur). Menüde Level 5'ten sonra açılır.
- **Yeni mıknatıslar (yalnızca Endless/Daily):** REPULSOR (kırmızı, iter; `Magnet.kind="repel"`) ve SLIDER (rayda kayar; `move_dx`). Tanıtım kartı `_show_new_magnet_card`, görülenler `Progress.data.magnets_seen`.
- **Süre:** ilk mıknatıs dokunuşundan kapıya (duraklatma düşülür); en iyi süre `Progress.best_times`; sonuç ekranında ⏱.
- **Ödüllü reklam yerleri (tek ünite):** level sonu DOUBLE COINS, aynı level'de 3 ölümde SKIP THIS LEVEL, günlük ödül x2, Endless +1 ❤️, mevcut CONTINUE ve kahraman kilidi.
- **Google Play Games:** `android_plugins/novaz_services` (Java; `PlayGamesV2` + `LocalNotify` singleton'ları) → `tools/build_services.sh` → `addons/novaz_services/bin/NovazServices-release.aar`. GDScript köprüsü `PlayGames.gd`; kimlikler `scripts/PlayGamesIds.gd` (**şu an boş → Play Games kapalı**). Kurulum: `docs/PLAY_GAMES_SETUP.md`. BOARD'da 🌍 GLOBAL, AWARDS'ta 🎮 PLAY GAMES (yalnızca yapılandırılınca görünür). 3 yeni ödül: shopper, endless10, daily_clear (toplam 21).
- **Yeni izin:** yalnızca `POST_NOTIFICATIONS` (diğerleri AdMob'dan zaten vardı). Gizlilik politikası güncellendi (`~/magnet_shift_policy`, yerel commit, push yok).
- **Mağaza:** `docs/STORE_LISTING.md` (en-US + 9 dil), görseller `~/Desktop/MagnetShift_Store_1.3.0/` (başlıklı/başlıksız ekran görüntüleri, ikon A/B, feature graphic, 37 sn tanıtım videosu .avi). Play Games görselleri `~/Desktop/MagnetShift_PlayGames/`.
- **Test düzeneği:** `tools/test_harness/` (stub'lı kopya, senaryolar, duman testi, otopilot, video kaydı). 50 level + 28 endless stage hatasız açıldı; ekranlar ekran görüntüsüyle kontrol edildi. **Telefonda henüz denenmedi** (bildirim, Play Games, reklamlar).
- **2026-11-21 telefon testi düzeltmesi:** mağaza butonları tıklanmıyordu (TouchScroll içeriği IGNORE yapıyordu) → TouchScroll artık kısa dokunuşu altındaki butona iletiyor (`_tap`). Kart yenileme lambda yakalama hatası düzeltildi (`ctx` sözlüğü). Her izlenen ödüllü reklam +10 coin (`AdManager.AD_BONUS_COINS`); mağazanın üstünde FREE COINS (reklam izle +10).
- AAB (Play Games kimliksiz deneme derlemesi): `~/Desktop/MagnetShift_1.3.0_code8.aab`. Kimlikler gelince `PlayGamesIds.gd` doldur → `build_services.sh` → `build_aab.sh` (code 8 henüz yüklenmedi, aynı kod kullanılabilir).

## 2026-11-18 — 1.2.1 (code 7): yeni GameAnalytics hesabı
- Eski GA hesabına girilemedi (hangi maille açıldığı bilinmiyor; şifre sıfırlama mailleri gelmedi). novazlabstudio@gmail.com ile **Sign in with Google** üzerinden yeni GA hesabı açıldı: organizasyon/stüdyo `novazlab`, oyun Magnet Shift (Android, SDK "Other", store Google Play).
- `AnalyticsManager.gd` yeni game/secret key'e geçirildi (init isteğiyle doğrulandı: 200 enabled). Eski anahtarlar: game key `278ef5f5a94a40c1092d68482e04f9d0` (eski hesap, destekten kurtarılırsa geçmiş veri orada).
- Başka değişiklik yok → izinler/Data safety aynı. İlk AAB code 6 idi (aşağıya bak).
- GA girişi: gameanalytics.com → Sign in with Google → novazlabstudio@gmail.com (şifre yok).
- Play Console code 6'yı "android.hardware.screen.portrait required hardware feature" uyarısıyla incelemeye göndermedi (dikey kilit bu özelliği örtük olarak zorunlu yapıyor). `tools/build_aab.sh` artık manifest'e `<uses-feature android:name="android.hardware.screen.portrait" android:required="false"/>` ekliyor; Code 6 Play'e yüklendiği için tekrar kullanılamaz → yeni AAB **code 7**: `~/Desktop/MagnetShift_1.2.1_code7.aab` (imza, 16 KB, manifest doğrulandı). Sıradaki code 8.
- **Güncelleme (2026-11-18):** Play Console Production'da "Active – Latest release: 6 (1.2.1)" görünüyor, yani code 6 (yeni GA anahtarları, portrait düzeltmesi YOK) yayına çıktı; screen.portrait yalnızca uyarıydı. Aynı gün kullanıcı **code 7'yi yükleyip incelemeye gönderdi** (Publishing overview: "Changes in review – Production 7 (1.2.1) – Start full rollout"; "Last published on November 10"). Managed publishing kapalı → onaylanınca otomatik yayın. Sıradaki code 8. Play'in önerileri (engelleyici değil): edge-to-edge eski API uyarısı, R8 optimizasyonu.

## 2026-11-09 (3) — 1.2.0 (code 5) derlendi, 2026-11-10 incelemeye gönderildi (full rollout); 1.1.0 6 Kasım'da yayına girdi
- `~/Desktop/MagnetShift_1.2.0_code5.aab` (imza + 16 KB doğrulandı). 1.1.0'dan beri android/addons/export ayarlarında yalnızca sürüm satırı değişti → izinler aynı, Data safety değişmez.
- İçerik: 9 bekçi + NEW GUARD kartı, FERRO, yeni ses butonu, AWARDS kaydırma, kapanış çökmesi düzeltmesi, ödüllü reklam tekrar sayma düzeltmesi. Sıradaki code 6.

## 2026-11-09 (2) — Ödüllü reklam iki kez sayılıyordu (düzeltildi, sonraki sürüme)
- Kullanıcı telefonda fark etti: kahramanlar 3 yerine 2 reklamda açılıyordu. Sebep: aynı uid + eski reklam nesnesinin sinyallere bağlı kalması → 2. reklam kapanınca 1. reklamın geri çağrısı da çalışıyordu (sayaç 1→3→6). CONTINUE +3 ❤️ reklamını da etkiliyordu (oturumdaki 2. kullanımda eski panelin geri çağrısı da tetikleniyordu).
- Düzeltme `AdManager._finish_rewarded/_detach_rewarded`. Sahte eklentiyle doğrulandı (eski: 1,3,6; yeni: 1,2,3). Canlı 1.1.0'da bu hata VAR; code 5 ile gider.

## 2026-11-09 — Yeni kahraman FERRO (3 reklamla açılır, sonraki sürüme)
- İnsansı değil, canlı bir **ferrosıvı damlası**: parlak siyah sıvı gövde, yanardöner kenar, altın gözler. Mıknatısa doğru gerçek ferrosıvı gibi diken çıkarır, hıza göre uzar, yere düşünce yaylanıp damlacık saçar, havada damlar, çekilince ağzı heyecanla açılır, hızla düşerken "o" yapar. Ayrıntı: CLAUDE.md → Kahramanlar.
- `HeroManager.FERRO_ID = 6`, `user://ferro_ads.dat`, GA `HeroUnlock:Ferro:*`. Menü üstte 4 / altta 3 kart; kilitliyken "NEW" rozeti. "Collector" ödül metni "Unlock an ad-reward hero".
- Test: menü, kilit penceresi, 3 reklam (stub) → açılıp seçiliyor; oyunda L7/L46; L46 FPS Cyborg ile aynı (52–54).

## 2026-11-07 — 9 yeni bekçi, ses butonu, ödül listesi kaydırma (sonraki sürüme)
- **Bekçiler (`GuardVisual.gd`):** her 5 level'de yeni tasarım: RUSTY (6-10), VOLT (11-15), TOXIC (16-20), CYCLOPS (21-25), MAGMA (26-30), FROST (31-35), PHANTOM (36-40), TITAN (41-45), OVERLORD (46-50). `GuardVisual.tier_for_level()`; aynı level'de tek sıralı bekçi renk varyantı (`alt`). Çarpışma kutusu değişmedi. Performans: iç animasyon 30 Hz + ekran dışında çizim yenilenmez → FPS eskisiyle aynı.
- **Yeni bekçi kartı:** kademenin ilk level'inde, ilk karşılaşmada "NEW GUARD" kartı (oyunu durdurmaz). Görülenler `progress.json` → `guards_seen`. GA olayı `Guard:Debut:<ad>`. Yakalanınca alt yazı "VOLT got you!".
- **Ses butonu (`SoundButtonVisual.gd`):** `style` "menu" (84x56, diğer üst butonlarla aynı çerçeve, SOUND/MUTED yazılı) ve "compact" (oyun içi 44x44). Degrade hoparlör, akan dalgalar, değişimde pop.
- **AWARDS kaydırma:** `TouchScroll.gd` (kendi dokunmatik kaydırıcımız: 1:1 sürükleme, atalet, uçlarda esneme). ScrollContainer satırların üstünden sürüklerken takılıyordu.

## 2026-11-06 (3) — Kapanış çökmesi düzeltildi (sonraki sürüme, code 5)
- Play Console'da 1.0.2'de 2 adet `SIGABRT recursive_mutex::lock` (1'er kullanıcı). Godot 4.6.3 resmi sembolleriyle çözüldü: `Main::cleanup -> GDScriptLanguage::finish -> GDScript::clear -> ... GDScript::UpdatableFuncPtr::~UpdatableFuncPtr`. Yani oyun kapanırken, AdMob eklentisinin static değişkenlerinde kalan AdManager lambda'ları silinirken çöküyor (oyuncu fark etmez ama oranı etkiler).
- Düzeltme `AdManager._release_plugin_callbacks()` (commit 66d6f2b): 1.1.0 (code 4) incelemedeyken yapıldı, o AAB'de YOK. Bir sonraki sürümle gider.
- Semboller: `godotengine/godot-builds` release 4.6.3-stable → `Godot_native_debug_symbols.4.6.3.stable.template_release.android.zip` (arm64 `libgodot_android.so`). NDK yok; ELF .symtab'tan Python ile adres → fonksiyon çözüldü.

## 2026-11-06 (2) — Ana sayfa, geri getirme, değerlendirme, mağaza metni
- Ana sayfa: Orbitron başlık, sade dekor, üst çubuk (BOARD/AWARDS/ses/LEVELS), CONTINUE + NEW GAME, günlük seri rozeti.
- Geri getirme: 18 yerel ödül + bildirimler, günlük seri (Progress.gd). Google Play Games yok → ücret/form yok.
- Oyun içi değerlendirme: kendi Godot Android eklentimiz (Play In-App Review). İzinler değişmedi.
- Mağaza metni `docs/STORE_LISTING.md`; yeni ekran görüntüleri `~/Desktop/MagnetShift_Store_1.1.0/`.
- 14 günlük test yeniden GEREKMEZ (bir kerelikti); güncelleme doğrudan production incelemesine gider.

## 1. Kısa özet

- **Oyun:** Magnet Shift. Godot 4.6, dikey mobil oyun, 50 level. Dokunduğun noktaya en yakın mıknatıs, parmak basılı kaldıkça oyuncuyu çeker. Coin topla, lazer ve bekçiden kaç, çıkış kapısına ulaş.
- **Mağazada yayında:** https://play.google.com/store/apps/details?id=com.novazlabstudio.magnetshift
- **Paket:** `com.novazlabstudio.magnetshift`. Geliştirici hesabı: novazlabstudio@gmail.com (Play Console, AdMob, GameAnalytics, GitHub aynı marka altında).
- **Repo:** https://github.com/novazlabstudio/magnet_shift (dal `main`).
- **Şu an:** 1.0.1 production'da. **1.0.2 (version code 3)** 2026-11-02'de Production'a yüklendi ve **incelemeye gönderildi** (Publishing overview → "Changes in review" altında görüldü). Managed publishing kapalı; onaylanınca otomatik yayınlanır. Yeni oturumda ilk iş: yayınlanıp yayınlanmadığını kontrol et.

## 2. Sürüm geçmişi

| Sürüm | Code | Nerede | İçerik |
|---|---|---|---|
| 1.0.0 | 1 | Closed testing (Alpha) | İlk sürüm. 12+ tester ile 14 gün kapalı test bu sürümle yapıldı. |
| 1.0.1 | 2 | Production (2026-10-29'da gönderildi, onaylandı) | Mac oturumunda yapılan düzeltmeler: Level 20→21 zinciri, platform x yorumu, bekçilerin düşmesi, zemin altına düşen mıknatıslar, MECH seçiminin kaybolması, kapı animasyonu; uzun ekran desteği (`keep_width`, çentik payı); Game Over'da "CONTINUE +3 ❤️"; ZAPPED/CAUGHT mesajı; müzik döngüsü; 5. kahraman BLAZE (3 ödüllü reklamla açılır). INTERNET ve ACCESS_NETWORK_STATE izinleri açıkça etkinleştirildi. |
| 1.0.2 | 3 | Production incelemesinde (2026-11-02 gönderildi) | Kullanıcı geri bildirimine göre: Level 1 eğitimi, ekran dışı mıknatıs okları, pause butonu (ayrıntı bölüm 3). |
| sonraki | **4** | — | Bir sonraki yüklemede `export_presets.cfg` → `version/code=4`. |

## 3. 1.0.2'de ne yapıldı (2026-11-02)

Oyuncu geri bildirimi: (a) mıknatısa dokunmaları gerektiğini anlamıyorlar, (b) ileri level'lerde üstteki mıknatıslar ekranda görünmüyor (sol/sağ üste dokununca çalışıyor ama kimse bilmiyor), (c) oyun sırasında menüye dönülemiyor.

- **Level 1 eğitimi** (`scripts/TutorialOverlay.gd`, yönetimi `GameManager._update_tutorial`): Sıradaki mıknatısın üstünde sarı halka + 👆, altta adım adım metin ("TAP & HOLD the magnet to fly to it" → "KEEP HOLDING... let go to drop" → "Now TAP & HOLD the next magnet" → "Now HOLD THIS ONE to reach the EXIT 🚪"; hedef ekran dışındaysa "Magnet above! TAP THE ARROW"). `user://tutorial_done.dat` yoksa gösterilir; Level 1 ilk kez bitince yazılır.
- **Ekran dışı mıknatıs okları** (`scripts/MagnetIndicators.gd`): Ekranın üstünde/altında kalan mıknatıslar için kenarda, sol ve sağ yarı için birer ok + mıknatıs ikonu. Oka dokunmak o mıknatısı seçer. Dokunuş görünür bir mıknatısa oktan daha yakınsa görünür olan seçilir (`GameManager._pick_magnet`). Level ≤5'te okun altında "TAP". Not: 854 yüksekliğindeki ekranlarda Level 1'in üstteki iki mıknatısı bile başta ekran dışındaydı.
- **Pause:** HUD sol üstte ❚❚ butonu. Panel: RESUME / MAIN MENU (MAIN MENU koşu skorunu ve canları sıfırlar, sonuç ekranındaki menü butonuyla aynı `_go_to_main_menu`). Uygulama arka plana atılınca otomatik pause. HUD yeniden dizildi (pause 6..50, skor, ses 160..204, LVL 212..330).
- **Analitik:** yeni GA design olayları `Level:Quit:LevelNN`, `Tutorial:Complete`.
- **Test:** Masaüstünde 480x1040 ve 480x854 ekran görüntüsüyle (ok seçimi, görünür mıknatısla karışmama, pause/resume). Kullanıcıya telefonda denemesi için debug APK verildi (`C:\dgn\MagnetShift_1.0.2_test.apk`); kullanıcı ardından production'a yüklemeye karar verdi.

## 4. Açık işler

1. 1.0.2'nin onaylanıp yayınlandığını kontrol et (incelemeye gönderildiği teyit edildi). Bir tester'da Ayarlar → Uygulamalar → Magnet Shift sürümü 1.0.2 görünmeli.
2. Yayından sonra kullanıcı geri bildirimini topla. Özellikle eğitimin ve okların anlaşılıp anlaşılmadığına GA'dan bak: `Tutorial:Complete` ve Level 1-5 Fail/Complete oranları, `Level:Quit:*`.
3. Closed testing - Alpha track'i isteğe bağlı olarak "Pause track" ile durdurulabilir (zorunlu değil). Testerlar Play Store'da "(Beta)" etiketi görüyor ama en yüksek version code kuralı gereği zaten production sürümünü alıyorlar (Alpha'da code 1 var). Etiketi kaldırmak isteyen tester opt-in linkinden ya da Play Store sayfasındaki "Leave" ile programdan çıkabilir; uygulama silinmez.
4. Kullanıcı ayrı bir **İHA oyunu** yaptı ve kapalı teste açacak. O oyun için **yeni bir Google Group** açılmalı (`magnet-shift-testers` kullanılmamalı). Play Console'da her uygulamanın track'leri ve 12 tester / 14 gün şartı ayrı, birbirine karışmaz. Paket adı `com.novazlabstudio.<oyunadi>` olmalı; AdMob'da ayrı app kaydı açılmalı (CLAUDE.md).
5. Keystore yedeği: bölüm 5'e bak.

## 5. Bilgisayarlar ve derleme

**Yayın derlemesi 2026-11-06'dan beri Mac'te (`./tools/build_aab.sh`).** Keystore: `~/MagnetShift-imza/release.keystore` (alias `magnetshift`, dosya SHA-256 `387e9a00…fc08dbc`); parola `~/MagnetShift-imza/imza_bilgileri.txt` içinde (repo dışında, chmod 600; içeriğini okuma/yazdırma). Betik Godot 4.6.3 (`/Applications/Godot 4.6.app`) ile `~/Desktop/MagnetShift_<ad>_code<kod>.aab` üretir, imzayı ve 16 KB hizalamayı doğrular. Windows PC'de artık AAB derlenmez (sürüm kodu çakışmasın). Keystore kaybolursa güncelleme yüklenemez (upload key sıfırlama zahmetli); kullanıcıya bulut/harici disk yedeğini hatırlat. Upload sertifikası SHA-256: `6C:C3:CF:F6:3A:7D:B7:5B:89:0E:50:73:0F:AE:E1:9B:4D:78:25:2D:E0:C6:9B:97:B9:19:FC:ED:D3:84:13:3B`.

**Windows PC ortamı (eski, artık yayın derlemesi yapılmıyor):**
- Proje: `C:\dgn\magnet_shift`. Godot 4.6.3 + aynı sürüm export şablonları: `C:\dgn\Godot_v4.6.3-stable_win64.exe\Godot_v4.6.3-stable_win64_console.exe`. Android build şablonu `android/build` (4.6.3.stable, Git'te yok). Android Studio + SDK kurulu; `keytool`: `C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe`.
- Çıktılar `C:\dgn\` altında: `Magnet Shift.aab` (en son sürüm, şu an 1.0.2), `Magnet Shift 1.0.0.aab`, `Magnet Shift 1.0.1.aab`, `MagnetShift_1.0.2_test.apk` (debug).
- Mac'te iki Godot var: 4.6.3 (`/Applications/Godot 4.6.app`, bu proje) ve 4.4.1 (`/Applications/Godot.app`, diğer oyunlar; bu projeyi onunla açma).

**Derleme komutları (Git Bash, proje klasöründe):**
- Import: `"$G" --headless --path . --import`
- Release AAB: `"$G" --headless --path . --export-release "Android" "../Magnet Shift.aab"` (önce eski dosyayı sürüm adıyla yeniden adlandır).
- Telefonda denemek için debug APK: `export_presets.cfg`'de geçici olarak `gradle_build/export_format=0` yap, `--export-debug "Android" "C:/dgn/....apk"`, sonra `export_format=1`'e geri al. Debug build otomatik **test reklamı** kullanır (AdMob riski yok). Debug APK, Play sürümünden farklı imzalı olduğu için telefondaki Play sürümü önce kaldırılmalı.
- Bilinen tuhaflıklar: Godot export bittikten sonra ("[ DONE ] export") bazen kapanmayıp asılı kalıyor; dosya yine de tamam, `timeout` ile çalıştır. Godot `project.godot`'ta `default_clear_color` satırının yerini değiştiriyor; içerik aynı, commit'e katmadan `git checkout -- project.godot` ile geri al.
- İmza kontrolü: AAB için `keytool -printcert -jarfile "Magnet Shift.aab"` (SHA-256 yukarıdakiyle aynı olmalı); APK için Android SDK `build-tools/*/apksigner.bat verify --print-certs`.
- Masaüstünde oyunu çalıştırmak GameAnalytics'e gerçek olay gönderir; test runner'da kapatma yöntemi CLAUDE.md "Masaüstünde Test" bölümünde.

## 6. Git / GitHub

- Bu Windows PC'nin varsayılan GitHub hesabı **`doganciraci`**; novazlabstudio reposuna push 403 veriyor. Push için kullanıcı novazlabstudio hesabından classic PAT (`repo` scope) oluşturup Git Bash'te kendisi çalıştırıyor: `git push "https://<TOKEN>@github.com/novazlabstudio/magnet_shift.git" main`. Token'ı remote URL'ye kaydetme; iş bitince token'ı revoke et. Claude token içeren komutu çalıştıramıyor (güvenlik engeli), push'u kullanıcı yapar.
- Repo public; kodda para harcatacak API anahtarı yok (GameAnalytics anahtarları ve AdMob ID'leri istemci tarafında zaten açık olan türden).
- Privacy policy ayrı repoda: https://novazlabstudio.github.io/magnet_shift_policy/ (`novazlabstudio/magnet_shift_policy`, tek `index.html`; yerel kopya `C:\dgn\magnet_shift_policy\index.html`). İletişim: novazlabstudio@gmail.com. Veri toplama değişirse (yeni SDK vb.) bu sayfa ve Data safety formu birlikte güncellenmeli.

## 7. Play Console

- **Track'ler:** Production (178 ülke + rest of world, full rollout), Closed testing - Alpha (1.0.0, tester = Google Group `magnet-shift-testers@googlegroups.com`, opt-in: https://play.google.com/apps/testing/com.novazlabstudio.magnetshift, grup: https://groups.google.com/g/magnet-shift-testers, feedback = novazlabstudio@gmail.com). Internal testing kullanılmadı.
- **Managed publishing kapalı** (kullanıcı tercihi): onay gelince otomatik yayınlanır.
- **Dersler:**
  - Sürüm yüklemek: Track → Create new release → `.aab` → release notes → Next → Save → **Publishing overview → Submit changes for review**. Save'den sonra gönderilmezse release "Draft" kalır. 1.0.1'de sadece ülke ayarı incelemeye gitmişti, release taslakta kalmıştı; Publishing overview'da Production altında sürüm satırının ("3 (1.0.2) – Start full rollout") olduğunu her zaman kontrol et.
  - İncelemede bir şey varken yeni gönderim "Restart review" uyarısı verir; yeniden başlatmak süreyi uzatır.
  - Gönderimden önce birkaç dakikalık "quick checks" çalışır; kırmızı "View issue" çıkarsa düzeltmeden gönderilmez (ilk seferde "Advertising ID declaration" eksikti).
  - Uyarı (warning) yayını engellemez; sadece Error engeller.
- **Kişisel geliştirici hesabı kuralı:** yeni her uygulama production'dan önce en az 12 opted-in tester ile 14 gün kapalı test istiyor (İHA oyunu için de geçerli). Testerların gerçekten açıp kullanması ve 1-2 geri bildirim önemli; production başvurusunda "testten ne öğrendin" soruluyor.
- **Store listing:** Kısa/uzun açıklama İngilizce. Görseller `C:\dgn\magnet_shift_store\` (icon_512.png, feature_graphic_1024x500.png; `icon.svg`'den headless Chrome ile üretildi). AI asset etiketi: ikon + feature graphic AI olarak işaretli. Kategori Game/Arcade.

## 8. Doldurulan formlar (yeni oyunda da şablon olarak kullanılabilir)

- Financial features: "My app doesn't provide any financial features". Health: yok. Government app: No. Sign in details (App access): No. Ads: Yes. Advertising ID: Yes (Advertising).
- Content rating (IARC): Category Game, tüm sorulara No (şiddet, korku, cinsellik, dil, madde, bodily humor, satın alma/kripto, kullanıcı etkileşimi, konum paylaşımı, suç).
- Target audience: **13-15, 16-17, 18+**. 13 yaş altı bilinçli olarak seçilmedi ("Designed for Families" → kişiselleştirilmiş reklam yasağı, AdMob geliri düşer).
- Data safety: veri toplanıyor; aktarımda şifreli; hesap oluşturma yok. Toplanan: **App activity → App interactions** (GameAnalytics; collected + shared; ephemeral değil; zorunlu; amaç Analytics) ve **App info and performance → Diagnostics** (AdMob; collected + shared; ephemeral değil; zorunlu; amaç Analytics). Konum, dosya vb. yok (manifest'te konum izni yok).

## 9. Önemli hatırlatmalar

- Release build gerçek reklam gösterir; kullanıcı kendi reklamına tıklamamalı. Telefonda release test edilecekse önce AdMob → Settings → Test devices'a telefon eklenmeli. Debug build otomatik test reklamı kullanır.
- Her yüklemede `version/code` artır (sıradaki: 4).
- Yeni HUD butonu eklenirse `_is_on_hud_button` listesine ekle (CLAUDE.md).
