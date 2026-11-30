# Magnet Shift — Proje Notları

## Genel Kurallar
- Oyun içi/UI metinleri kodda **İngilizce** yazılır (kaynak dil); 1.4.1'den beri Türkçe desteği var: çeviriler `scripts/lang_tr.gd` (anahtar = İngilizce metnin birebir aynısı), dil yöneticisi `Lang` autoload'u.
  - Düz metin Label/Button'a yazılırsa otomatik çevrilir. `%d/%s` içeren, `+` ile birleştirilen ya da `draw_string` ile çizilen metinler kodda `Lang.t("...")` ile sarılmalı. İngilizce çoğul eki için `Lang.plural(n, "S")`.
  - Yeni metin eklerken `lang_tr.gd`'ye Türkçesini de ekle (yer tutucu SIRASI aynı kalmalı). Oyuncu adı gibi kullanıcı metinlerinde `auto_translate_mode = DISABLED`.
  - Özel adlar çevrilmez: Magnet Shift, Polarity Dash, Magnet Vortex, kahraman ve bekçi adları.
  - Dil: yeni kurulumda telefonun dili (tr → Türkçe), 1.4.1'den önce yüklemiş olanlar İngilizce; Ayarlar → DİL. Kayıt `Progress.data["lang"]`.
  - Font: `fonts/MagnetDisplay-Bold.ttf` = Orbitron + ğ Ğ ş Ş İ (`tools/fonts/build_magnet_display.py`; Orbitron adı lisansta korumalı, o yüzden farklı ad).
  - Test: `MS_LANG=tr ./tools/test_harness/shoot.sh tour` → Türkçe ekran turu (taşma kontrolü).
- Android paket adı: `com.novazlabstudio.magnetshift` (kişisel isim yerine stüdyo markası "novazlabstudio" kullanılıyor — Gmail hesabıyla tutarlı). İleride yazılacak diğer oyunlarda da aynı prefix: `com.novazlabstudio.<oyunadi>`.

## AdMob Entegrasyonu (2026-09-28 tamamlandı)
Canlar bitince rewarded (ödüllü) reklam gösteriliyor.

- AdMob hesabı: aynı Gmail (novazlabstudio) üzerinden yönetiliyor; ileride yazılacak her oyun için AdMob'da ayrı bir "app" kaydı açılacak.
- AdMob App ID: `ca-app-pub-5920018930695278~4393848565`
- Rewarded Ad unit ID (ExtraLife): `ca-app-pub-5920018930695278/5551017561`
- Plugin: Godot AssetLib → **poing.studios "AdMob" v5.1.0** (Godot 4.2 uyumlu), `addons/admob/`.
  - Bu plugin'in kendi Claude Code skill dosyaları var: `addons/admob/skills/*/SKILL.md`. Ama bu örnekler kurulu sürümün gerçek API'siyle tam örtüşmüyor (ör. `ConsentInformation` static değil, instance metod adları farklı). Yeni bir reklam formatı (interstitial, banner vb.) eklerken SKILL.md'yi rehber olarak oku ama örnek kodu kurulu `addons/admob/gdscript/src/**/*.gd` dosyalarındaki gerçek API ile karşılaştırıp doğrula.
- `scripts/AdManager.gd` (autoload): SDK init + UMP/GDPR consent akışı + rewarded reklamı sürekli arka planda önceden yükleyip hazır tutuyor. `OS.is_debug_build()` true iken otomatik Google'ın resmi test ID'sini kullanıyor, release build'de gerçek ID'ye geçiyor — reklamına kendin tıklayıp AdMob politikasını ihlal etme riskini önlemek için.
- **Tekrar sayma hatası (2026-11-09 düzeltildi):** eklentide tüm reklamlar tek `RewardedAdLoader`'dan geldiği için aynı uid'yi taşır; biten `RewardedAd` nesnesi sinyallere bağlı kalınca sonraki reklamın kapanışı eski geri çağrıyı da tetikliyordu (kahraman 2 reklamda açılıyordu, 1→3→6). Şimdi `AdManager._finish_rewarded` sonucu tek sefer bildirir, `_detach_rewarded` sinyalleri koparır. Yeni reklam formatı eklerken aynı deseni kullan.
- `scripts/GameManager.gd::_show_game_over()` içinde en üstteki "CONTINUE +3 ❤️" butonu (altında "keep your N coins") var; ödül kazanılırsa can 3'e resetlenip aynı level (skor sıfırlanmadan) yeniden yükleniyor.
- Release'e geçmeden önce Play Console → App content → Ads kısmında "Yes, my app contains ads" işaretlenmeli.

## Bilinen GDScript Tuzağı
GDScript'te (Godot 4) aynı fonksiyon içindeki iki ayrı lambda, dışarıdaki bir `bool`/`int`/`String` gibi value-type değişkeni **kopya olarak** yakalar — biri değiştirse diğeri görmez. Bu yüzden `AdManager.gd`'de ödül bilgisini paylaşmak için bare `bool` yerine `Dictionary` (`{"earned": false}`) kullanıldı. Birden fazla async callback/signal'ın state paylaştığı her yerde (AdMob, HTTP request, çoklu tween completion vb.) aynı desene dikkat et.

## Level Verisi Kuralları (`GameManager.gd::get_level_data`)
- Tasarım koordinatı 480x854. Level 4'ten itibaren level yüksekliği `854 + (n-3)*120`; y değerleri `scale_y = lh/854` ile ölçeklenir.
- **Platform `Vector4(x, y, w, h)`: x SOL kenar, y merkez.** Kod merkeze çevirir (`x + w/2`). Sağ platformlarda `x + w = 455` (sağ duvarın iç kenarı), soldakiler x=25'ten başlar. Coin ve guard'lar platform ortasına göre yazılmıştır.
- `extra_magnets`: x=50/430 olanlar (duvar mıknatısları) 854'lük tasarım koordinatında → ölçeklenir. **x=80/400 olan dizi zaten mutlak level koordinatında → ölçeklenmez.** Birbirine 56px'den yakın mıknatıslar tekilleştirilir.
- Level 21–50 sahneleri `CreateLevels.gd` ile Level20'den üretildi; yeni level eklerken `next_level_path` zincirini kontrol et (Level 20'de bir ara boş kalmıştı).
- Guard'lar platform kenarını ray ile algılar ve `patrol_distance` sınırında döner.

## Ekran / UI Yerleşimi
- `stretch/aspect = keep_width`: genişlik hep 480, uzun telefonlarda viewport dikeyde uzar (siyah bant yok). Geniş ekranda (tablet) yanlarda bant olur.
- Sabit koordinatlı paneller 854'e göre çizilir, sonra `ScreenUtil.shift_children(..., ScreenUtil.center_offset(self))` ile ortalanır. Üst çubuktaki öğeler (HUD, BOARD/LVL, SKIP) ise `ScreenUtil.safe_top(self)` kadar aşağı itilir (çentik). Yeni ekran/panel eklerken aynı deseni kullan.
- Müzikler import ayarında `loop_mode=2` (Forward) ile kesintisiz döner.
- HUD soldan sağa: pause butonu (6..50), skor, ses butonu (160..204), LVL rozeti (212..330), sağda toplam skor + canlar. Dokunuş `_input`'ta işlendiği için HUD'a yeni buton eklenirse `_is_on_hud_button` listesine de eklenmeli, yoksa butona basmak mıknatısı da tetikler.

## Kontrol, Göstergeler, Pause
- Dokunulan noktaya **en yakın mıknatıs** (dünya koordinatında) basılı tutulduğu sürece oyuncuyu çeker; birden çok parmakta son basılan geçerli.
- `MagnetIndicators.gd` (UILayer): ekranın üstünde/altında kalan mıknatıslar için kenarda ok; her kenarın sol/sağ yarısında en yakın olan gösterilir, Level ≤5'te altında "TAP" yazar. Oka dokunmak o mıknatısı seçer (`_pick_magnet`), ama dokunuş görünür bir mıknatısa oktan daha yakınsa görünür olan seçilir.
- `TutorialOverlay.gd`: Level 1'de, `user://tutorial_done.dat` yoksa gösterilir (Level 1 ilk kez bitince yazılır). Hedef seçimi `GameManager._tutorial_target`: oyuncunun üstündeki en yakın mıknatıs, çıkış mıknatısı her zaman aday. Hedef ekran dışındaysa el oku gösterir.
- Pause: `get_tree().paused`; `PausePanel` `PROCESS_MODE_ALWAYS`. MAIN MENU sonuç ekranındakiyle aynı `_go_to_main_menu` (koşu skoru/canlar sıfırlanır). Uygulama arka plana atılınca (`NOTIFICATION_APPLICATION_PAUSED`) otomatik duraklar; `FOCUS_OUT` bilerek kullanılmıyor. Sahne değiştirmeden önce `paused` false yapılmalı.
- GA Design olayları: `Level:Quit:LevelNN` (pause'dan menüye çıkış), `Tutorial:Complete`.

## Masaüstünde Test
- Mac: `"/Applications/Godot 4.6.app/Contents/MacOS/Godot"`. Projeyi doğrudan değil, kopyasında (AnalyticsManager/AdManager stub'lı, `config/custom_user_dir_name` ayrı) çalıştır; gerçek GA olayı ve reklam gitmesin.
- Godot 4.6.3 (Windows): `C:\dgn\Godot_v4.6.3-stable_win64.exe\Godot_v4.6.3-stable_win64_console.exe`. Görsel test için geçici bir runner sahnesi `--resolution 480x1040` / `480x854` ile çalıştırılıp `get_viewport().get_texture().get_image()` ile ekran görüntüsü alınabilir.
- Masaüstünde çalıştırınca `AnalyticsManager` gerçek GA'ya istek atar: runner'da `is_enabled=false`, `http_init/http_events.cancel_request()` ve `_on_init_completed` bağlantısını koparmak gerekir.

## Sürüm
- Proje Godot 4.6 ile kaydedilmiş (`config/features` 4.6, sahnelerde `unique_id`). Mac'te `/Applications/Godot 4.6.app` (4.6.3 + şablonlar) var; `/Applications/Godot.app` 4.4.1 diğer oyunlar için, Magnet Shift'i onunla açma.
- Play Console'a her yüklemede `export_presets.cfg` → `version/code` artırılmalı (1.0.0=1, 1.0.1=2, 1.0.2=3, 1.1.0=4, 1.2.0=5, 1.2.1=7 (code 6 yüklendi ama manifest uyarısıyla kullanılmadı), 1.3.0=8, 1.4.0=9 (2026-11-30 yayında; 1.3.1 hiç yüklenmedi), 1.4.1=10 (Türkçe)).
- Release keystore ve export parolaları sadece Windows PC'de; ayrıntı ve derleme komutları PROGRESS.md bölüm 5.

## Analitik
- `AnalyticsManager` Complete/Fail olaylarında gerçek `attempt_num` gönderir (`user://ga_attempts.json`, Complete'te sıfırlanır); `os_version` cihazdan okunur.
- Testlerde GameAnalytics'e gerçek olay gitmemesi için autoload'u stub ile değiştir.

## Kahramanlar
- 0=Cyborg, 1=Pink, 2=Shadow (Lvl 5), 3=Mech (Lvl 10), 4=Blaze, 5=Polaris, 6=Ferro. Çizimler `PlayerVisual.gd`; menüdeki 0–3 önizlemeleri `MainMenu.gd::_get_hero_preview_script` içinde ayrı kopya, reklamla açılanlar (4, 5, 6) doğrudan `PlayerVisual` (`preview_hero`) kullanıyor. Adlar tek yerde: `HeroManager.HERO_NAMES`.
- Menü: üstte 4, altta 3 kart (reklamla açılanlar), `per_row = [4, 3]`. Ferro kilitliyken kartında "NEW" rozeti var.
- **Blaze, Polaris ve Ferro 3'er ödüllü reklamla açılır** (`HeroManager.AD_HEROES`; ilerleme `user://blaze_ads.dat`, `user://polaris_ads.dat`, `user://ferro_ads.dat`). Her reklam oyuncunun ayrı dokunuşuyla başlar, ödül her izlemede kaydedilir (AdMob kurallarına uygun: isteğe bağlı, ödül önceden açıkça yazılı). Pencere: `MainMenu.gd::_show_ad_unlock(ui, hero_id, renk)`.
- Polaris (`_draw_polaris`) bacaksız süzülür; kahraman çizimlerinde `draw_set_transform` KULLANMA: ölüm animasyonu tüm çizime `draw_set_transform_matrix` uyguluyor, iç çağrı onu bozar (elips için nokta listesi kullan).
- **Ferro** (`_draw_ferro`, `_ferro_update`): insansı değil, canlı ferrosıvı damlası. Kontur = elips + dalgalanma + diken katkısı (`_fx_r`), açıya göre yıldız biçimli olduğu için gövde merkezden üçgen yelpazeyle çizilir (`_fx_fan` → `RenderingServer.canvas_item_add_triangle_array`; draw_polygon üçgenleme hatası riski yok, ölüm dönüşümü de uygulanır). Dikenler mıknatıs yönüne döner (vitrinde 4.6 sn'de bir sahte mıknatıs), hıza göre uzar, yere düşünce yaylanır + damlacık saçar. Kenardaki yanardöner çizgi diken bölgesinde sönük (polyline köşeleri dikenleri doldurmasın), dikenlere ayrı gümüş kenar çizilir.
- Şimdilik ExtraLife ile aynı rewarded ad unit kullanılıyor; AdMob'da ayrı bir "HeroUnlock" unit'i açılırsa raporlar ayrışır.
- GA Design olayları: `HeroUnlock:<Blaze|Polaris|Ferro>:Ad1..Ad3`, `HeroUnlock:<ad>:Unlocked` — kaç kişinin hangi adımda bıraktığı görülebilir.
- Yeni kahraman eklerken: `HeroManager.HERO_COUNT/HERO_NAMES` (+ reklamlıysa `AD_HEROES`), `PlayerVisual._draw_hero` + `HERO_ACCENTS`, `Player.VOICE_PITCH`, menüdeki `hero_names/hero_colors/hero_locked/per_row` birlikte güncellenmeli.

## Ölüm, Çıkış ve Level Girişi Animasyonları
- Ölüm (`Player.die(cause)` → "laser" | "guard"): `PlayerVisual.play_death` kahramanı kendi çiziminde tutar (titreme/kömürleşme/devrilme veya fırlayıp dönme), `DeathFX.gd` çevredeki efektleri çizer (şimşek arkları, kıvılcım, alev, duman, kül / darbe halkası, yıldız, dişli). `GameManager.on_player_death_started` kamerayı kahramana kilitler (zoom 1.9, sarsıntı, vinyet, renkli flaş). Süre `Player.DEATH_TIME`; bitince `player_died` → sonuç ekranı.
- Çıkış (`ExitDoor._play_enter_animation`): kahraman 0.55 sn spiral çizip parlayarak girdaba çekilir, `ExitVisual.play_enter` ışık sütunu/içe akan çizgiler/patlama/şok halkası çizer, `GameManager.on_exit_started` kamerayı kapıya kilitler; `level_complete` 0.5 sn sonra.
- Odak sırasında kamera oyuncudan ayrılıp level köküne taşınır (`_focus_camera`), alt sınırı gevşetilir; zemin ve duvarlar bu yüzden aşağıda 600 px uzatıldı.
- Level girişi (`_play_level_intro`): "LEVEL N" + tema adı başlığı ve `SpawnFX.gd` ışınlanma.
- Ses efektleri `audio/sfx/*.wav` — `tools/gen_sfx.py` ile sıfırdan sentezlenir (lisanslı ses yok; macOS `say` sesleri ticari kullanımda yasak olduğu için kullanılmadı). Çalma: `SoundManager.play_sfx(ad, db, pitch)`; ses kapalıysa çalmaz. "Ahh!" perdesi kahramana göre `Player.VOICE_PITCH`.

## Arka Planlar (`LevelBackdrop.gd`)
- Tema level'in `bg` renginin tonundan seçilir: sky (açık), ocean, nebula, aurora, crystal, inferno, desert, void (gri/siyah). Yerleşim `level*7919` tohumuyla değişir; renkler level paletinden.
- Katmanlar: ekrana sabit degrade (CanvasLayer -20), far/mid/near parallax (0.12/0.32/0.6), `anim` (yıldız parıltısı, kuzey ışığı, lav nabzı — her kare çizilir), ekrana sabit parçacıklar (CanvasLayer -5).
- far/mid/near level açılırken SubViewport'ta bir kez resme pişirilir (1.0/0.75/0.5 çözünürlük), `BLEND_MODE_PREMULT_ALPHA` ile çizilir. Pişirmeden önce L50'de 1779 çizim çağrısıydı; sonra 313 (eski bina arka planlı sürüm 417).

## Skor Tablosu (BOARD, `Leaderboard.gd`)
- Her koşu (Level 1'den ya da sıfırlanan skorla başlayan oyun) tek satır; `user://current_run.txt` koşu kimliği. Satır her level bitişinde ve game over'da `Leaderboard.record` ile güncellenir; skor sıfırlayan her yer `GameManager._reset_run()` kullanır (yeni koşu açar).
- Eski hata: kayıt yalnızca game over'da ve Level 50 bitince yazılıyordu; MAIN MENU / RESTART / PLAY / uygulamayı kapatma skoru kaydetmeden siliyordu → tablo neredeyse hiç dolmuyordu.
- Dosya `user://leaderboard.json`; eski ikili `leaderboard.dat` ilk okumada taşınır (silinmez). En iyi 5, 0 puan yazılmaz.

## Ana Sayfa (1.1.0)
- Üst çubuk: BOARD (skor tablosu), AWARDS (ödüller), ses simgesi, LEVELS. Ses eskiden PLAY altında büyük butondu.
- Başlık ve butonlar Orbitron (`fonts/Orbitron-Bold.ttf`, SIL OFL) — `UIFont.title(harf_aralığı)`. Başlıktaki tarayıcı çizgi/kesikli ayraç/köşe parantezleri kaldırıldı.
- `max_level > 1` ise ana buton "CONTINUE" (en yüksek açık level'den başlar) + küçük "NEW GAME" (Level 1). Değilse "PLAY".

## Oyuncuyu Geri Getirme (`Progress.gd`, autoload) — tamamen yerel
- Google Play Games kullanılmadı (ek kurulum/form istemesin diye). Veriler `user://progress.json`.
- AWARDS: 18 yerel ödül (`Progress.AWARDS`), açılınca üstten bildirim + `trophy` sesi; GA olayı `Award:<id>`. Ödüller oyun içi avantaj vermez (reklam gelirini azaltmasın diye).
- Günlük seri: o gün en az bir level bitirilince sayılır; ana sayfada "🔥 N-DAY STREAK" rozeti.
- Kancalar: `GameManager._on_coin_collected` → `on_coin`, `_on_level_complete` → `on_level_complete`, `_on_player_died` → `on_death`, menüde reklamla kahraman açılınca `on_hero_unlocked`.

## Oyun İçi Değerlendirme (Google Play In-App Review, ücretsiz)
- Godot Android eklentisi (v2): kaynak `android_plugins/inapp_review/` (Java), derleme `tools/build_inapp_review.sh` → `addons/inapp_review/bin/InAppReview-release.aar` (commit'li). Export eklentisi `addons/inapp_review/export_plugin.gd` AAR'ı ve `com.google.android.play:review:2.0.2` bağımlılığını ekler; `project.godot` editor_plugins'te etkin olmalı.
- GDScript: `Progress.maybe_request_review(level, stars)` — Level ≥5 ve ≥2 yıldızda, en fazla 3 kez, aralarında ≥21 gün; sonuç ekranından 1.8 sn sonra. "Beğendin mi?" ara sorusu YOK (Google politikası). Pencereyi göstermeye Google karar verir; yalnızca Play'den kurulan sürümde çalışır.
- Doğrulandı: APK'da eklenti sınıfı + kayıt var, izin listesi önceki sürümle birebir aynı (Data safety değişmez).

## Mağaza Sayfası
- Metinler `docs/STORE_LISTING.md` (başlık/kısa/uzun açıklama, karakter sınırları kontrollü). Ekran görüntüleri 1080x1920 (Play 2:1 oran sınırı: 720x1560 kabul edilmez).

## 1.3 Sistemleri (ayrıntı PROGRESS.md)
- Autoload'lar: `PlayGames` (Play Games köprüsü; eklenti/APP_ID yoksa sessiz), `Notifier` (yerel bildirim), `RunMode` (""=kampanya, "endless", "daily"). Endless/Daily `scenes/Endless.tscn` + `GameManager`; `get_level_data()` modda `RunMode.remix()` döner. Modda kampanya kaydına (skor, can, yıldız, max level, GA progression) dokunulmaz.
- Coin: `Progress.on_coin()` hem `coins_total` hem `wallet` artırır; harcama yalnızca `Progress.spend()` ile. Yeni satın alınabilir ekleme: `Progress.TRAILS` ya da benzeri katalog + `_show_shop`.
- Sonuç paneli butonlarını değiştirmek için `_rebind(btn, yazı, Callable)`; modlar için `_present_panel(...)`. Tanıtım kartları "intro_card" grubunda, sonuç ekranında silinir.
- Android eklentisi değişirse `tools/build_services.sh` (AAR commit'li). Play Games kimlikleri `scripts/PlayGamesIds.gd`; APP_ID değişince AAR yeniden derlenmeli.
- Test: `tools/test_harness/README.md` (Runner senaryoları; mağaza görüntüsü 1080x1920 ve video).

## 1.4: Çevrimiçi Sıralama (kendi sunucumuz) ve ARCADE
- Sunucu `server/` (Go + PostgreSQL), ortak stüdyo sunucusu (Aruba) üzerinde `https://api.novazlabstudio.com/magnetshift/`. Ayrıntı ve komutlar `docs/SERVER.md`. Sunucu kodu değişince: testler (yerel PG) → `./server/deploy/deploy.sh release`. Gök Akını aynı makinede (`/dronestrike/`, 8080/8081) — onun dosyalarına/servisine dokunma; Magnet Shift portları 8090/8091.
- İstemci `Online` (autoload): `Online.submit(board, değer, süre_sn, level)`; sıralamalar `campaign|dash|vortex` (Endless/Daily sıralaması yok). Campaign: level bitince `Progress.campaign_points` (100 + 10×coin + 3 yıldızda 50), sunucu dönemde level başına en iyiyi toplar. Sunucu sınırları `server/config.go` (ör. Dash ≤ 18 m/sn, level puanı ≤ 700). Oyunda puan/hız değişirse bu sınırları da güncelle.
- Daily Challenge günü `RunMode.CHALLENGE_UTC_OFFSET = +3 sa` (Türkiye saati; sunucu dönemleriyle aynı).
- Sürüm: `project.godot` `config/version` (ayarlar ekranı ve sunucu kaydı bunu okur) ve `export_presets.cfg` `version/name` birlikte güncellenir.
- Üst çubuk: BOARD · AWARDS · SHOP · ⚙ SETTINGS (ses, oyuncu adı, gizlilik) · LEVELS. ARCADE: CONTINUE altında iki büyük buton; hak iki oyun ortak (günde 2 ücretsiz, 1 reklam = 3 oyun; `Progress.arcade_*`).
- Ekranlar: `OnlineBoard.open(katman, "dash")`, `NameDialog`. Başsız (headless) çalışmada Online hiç bağlanmaz; test düzeneği `OnlineKeys.gd`'yi kopyaya almaz (sahte oyuncu oluşmasın), sahte sunucu `Runner.fake_server`.
- ARCADE: `ArcadeKit.start(mod)` hak/reklam kapısı, sahneler `scenes/PolarityDash.tscn`, `scenes/MagnetVortex.tscn`; çizimler tek düğümde `_draw` (fizik motoru yok). Coin'ler tur sonunda `Progress.add_coins` ile cüzdana. Sonuç `Progress.on_arcade_result` → rekor + ödül + `Online.submit`.
