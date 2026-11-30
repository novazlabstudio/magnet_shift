extends Node2D

const ScreenUtil = preload("res://scripts/ScreenUtil.gd")
const Leaderboard = preload("res://scripts/Leaderboard.gd")
# Bu yükseklikten kısa ekranlarda (16:9) menü sıkıştırılır; uzunlarda içerik bu yüksekliğe göre ortalanır
const MENU_TALL_H := 900.0

var time: float = 0.0
var play_btn: Button
var title_lbl: Label
var shift_lbl: Label
var sound_btn: Button
var music_player: AudioStreamPlayer = null

func _ready():
	RunMode.clear()
	SoundManager.load_setting()
	HeroManager.load_hero()
		# TEST: onboarding'i her seferinde göster
	#if FileAccess.file_exists("user://onboarding_done.dat"):
	#	DirAccess.remove_absolute(OS.get_user_data_dir() + "/onboarding_done.dat")
	_build()
	_play_menu_music()
	# Çevrimiçi sıralama: dönem ödülleri (ilk 3) menü açılınca sorulur, gelirse coin + bildirim
	Online.rewards_granted.connect(_on_online_rewards)
	Online.check_rewards()
	# Dönem sonu sonuçları: biten gün/hafta/ay/sezonda kaçıncı olunduğu ve kazanılan coin (bir kez)
	Online.fetch_results(func(list: Array, upto: String):
		if not list.is_empty() and is_instance_valid(self):
			_results_shown = true
			_show_results_when_free(list, upto, 0))

var _results_shown := false
static var _reopen_settings := false   # dil değişince menü yeniden kurulur; ayarlar tekrar açılsın

# Günlük ödül / tanıtım penceresi açıksa kapanmasını bekler (en çok ~40 sn)
func _show_results_when_free(list: Array, upto: String, tries: int) -> void:
	if not is_inside_tree():
		return
	var ui = get_node_or_null("UI")
	if ui == null:
		return
	var busy = ui.get_node_or_null("DailyReward") != null or ui.get_node_or_null("OnboardingOverlay") != null
	if busy and tries < 60:
		get_tree().create_timer(0.7).timeout.connect(func(): _show_results_when_free(list, upto, tries + 1))
		return
	ResultsPopup.open(ui, list, upto)

func _on_online_rewards(rewards: Array) -> void:
	# Sonuç penceresi aynı ödülleri zaten gösteriyor; o yoksa (ör. eski dönem) kısa bildirim
	await get_tree().create_timer(2.5).timeout
	if _results_shown or not is_inside_tree():
		return
	var names = {"campaign": "CAMPAIGN", "dash": "POLARITY DASH", "vortex": "MAGNET VORTEX"}
	var periods = {"day": "DAILY", "week": "WEEKLY", "month": "MONTHLY", "quarter": "SEASON"}
	var medals = ["🥇", "🥈", "🥉"]
	for r in rewards:
		var rank = clampi(int(r.get("rank", 1)), 1, 3)
		Progress.toast(medals[rank - 1], Lang.t("%s %s · #%d") % [Lang.t(periods.get(str(r.get("period")), "")), Lang.t(names.get(str(r.get("board")), "")), rank],
			Lang.t("+%d COINS") % int(r.get("coins", 0)))
	SoundManager.play_sfx("trophy", -4.0)

func _play_menu_music():
	var path = "res://audio/music_01.wav"
	var stream = load(path)
	if stream:
		music_player = AudioStreamPlayer.new()
		music_player.stream = stream
		music_player.volume_db = -10.0
		add_child(music_player)
		if SoundManager.is_on():
			music_player.play()
		music_player.finished.connect(func():
			if SoundManager.is_on():
				music_player.play()
		)

func _load_max_level() -> int:
	if not FileAccess.file_exists("user://max_level.dat"):
		return 1
	var f = FileAccess.open("user://max_level.dat", FileAccess.READ)
	if f:
		var val = f.get_8()
		f.close()
		return clamp(val, 1, 50)
	return 1

func _load_all_stars() -> Array:
	var result = []
	for i in 50:
		result.append(0)
	if not FileAccess.file_exists("user://stars.dat"):
		return result
	var f = FileAccess.open("user://stars.dat", FileAccess.READ)
	if f:
		for i in 50:
			result[i] = f.get_8()
		f.close()
	return result

func _build():
	var canvas = Node2D.new()
	canvas.set_script(_get_bg_script())
	add_child(canvas)

	var ui = CanvasLayer.new()
	ui.name = "UI"
	add_child(ui)

# ── Logo ──
	var logo = Node2D.new()
	logo.set_script(_get_logo_script())
	logo.position = Vector2(240, 126)
	logo.scale = Vector2(1.08, 1.08)
	ui.add_child(logo)

	# ── Başlık arka dekor (dönen halka + parçacık) ──
	var title_decor = Node2D.new()
	title_decor.set_script(_get_title_decor_script())
	title_decor.position = Vector2(240, 262)
	ui.add_child(title_decor)

	# ── Üst çubuk: BOARD, AWARDS · ses · LEVELS ──
	var max_lvl = _load_max_level()
	var top_bar = []
	top_bar.append_array(_top_button(ui, Vector2(14, 14), 84.0, "podium", Color(1.0, 0.75, 0.0), "BOARD", func(): OnlineBoard.open(ui)))
	top_bar.append_array(_top_button(ui, Vector2(104, 14), 84.0, "trophy", Color(1.0, 0.5, 0.85), "AWARDS", func(): _show_awards(ui)))
	top_bar.append_array(_top_button(ui, Vector2(194, 14), 84.0, "shop", Color(0.35, 0.9, 1.0), "SHOP", func(): _show_shop(ui)))
	top_bar.append_array(_top_button(ui, Vector2(374, 14), 84.0, "portal", Color(0.3, 1.0, 0.5), "LEVELS", func(): _show_level_select(ui)))
	# Ayarlar (1.4): ses aç/kapa, oyuncu adı, gizlilik politikası. Eskiden burada doğrudan ses butonu vardı.
	top_bar.append_array(_top_button(ui, Vector2(284, 14), 84.0, "gear", Color(0.75, 0.8, 1.0), "SETTINGS", func(): _show_settings(ui)))
	# Cüzdan (sağ) ve günlük ödül (sol) hapları üst çubuğun altında
	top_bar.append_array(_build_wallet_pill(ui))
	top_bar.append_array(_build_gift_pill(ui))

	# ── Başlık: Orbitron, iki satır (süs çizgileri kaldırıldı: harflerin üstünden geçiyorlardı) ──
	title_lbl = Label.new()
	title_lbl.text = "MAGNET"
	title_lbl.position = Vector2(0, 192)
	title_lbl.size = Vector2(480, 72)
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_override("font", UIFont.title(6))
	title_lbl.add_theme_font_size_override("font_size", 54)
	title_lbl.add_theme_color_override("font_color", Color(0.55, 0.95, 1.0, 1.0))
	title_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.55, 1.0, 0.9))
	title_lbl.add_theme_constant_override("shadow_outline_size", 16)
	title_lbl.add_theme_constant_override("outline_size", 6)
	title_lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.15, 0.3, 1.0))
	ui.add_child(title_lbl)

	shift_lbl = Label.new()
	shift_lbl.text = "SHIFT"
	shift_lbl.position = Vector2(0, 258)
	shift_lbl.size = Vector2(480, 72)
	shift_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shift_lbl.add_theme_font_override("font", UIFont.title(14))
	shift_lbl.add_theme_font_size_override("font_size", 54)
	shift_lbl.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 1.0))
	shift_lbl.add_theme_color_override("font_shadow_color", Color(0.85, 0.3, 1.0, 0.85))
	shift_lbl.add_theme_constant_override("shadow_outline_size", 14)
	shift_lbl.add_theme_constant_override("outline_size", 6)
	shift_lbl.add_theme_color_override("font_outline_color", Color(0.25, 0.0, 0.3, 1.0))
	ui.add_child(shift_lbl)

	var tag_lbl = Label.new()
	tag_lbl.text = "TAP · ATTRACT · ESCAPE"
	tag_lbl.position = Vector2(0, 334)
	tag_lbl.size = Vector2(480, 22)
	tag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag_lbl.add_theme_font_override("font", UIFont.title(3))
	tag_lbl.add_theme_font_size_override("font_size", 13)
	tag_lbl.add_theme_color_override("font_color", Color(0.55, 0.8, 1.0, 0.9))
	ui.add_child(tag_lbl)

	# ── Günlük seri rozeti (oyuncuyu her gün geri çağırır) ──
	var streak = Progress.streak_info()
	var compact_top = ScreenUtil.viewport_height(self) < MENU_TALL_H
	if streak["count"] >= 1:
		var st_lbl = Label.new()
		st_lbl.text = Lang.t("🔥 %d-DAY STREAK") % streak["count"] + ("" if streak["today"] else Lang.t("  ·  PLAY TODAY!"))
		st_lbl.position = Vector2(0, 356 if compact_top else 362)
		st_lbl.size = Vector2(480, 22)
		st_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		st_lbl.add_theme_font_override("font", UIFont.title(2))
		st_lbl.add_theme_font_size_override("font_size", 12)
		st_lbl.add_theme_color_override("font_color", Color(1.0, 0.65, 0.25) if streak["today"] else Color(1.0, 0.85, 0.35))
		ui.add_child(st_lbl)

	var hero_title = Label.new()
	hero_title.text = "SELECT HERO"
	hero_title.position = Vector2(0, 382 if compact_top else 390)
	hero_title.size = Vector2(480, 20)
	hero_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hero_title.add_theme_font_override("font", UIFont.title(3))
	hero_title.add_theme_font_size_override("font_size", 12)
	hero_title.add_theme_color_override("font_color", Color(0.68, 0.72, 0.98, 0.95))
	ui.add_child(hero_title)

	# ── Hero kartlar ── (kısa ekranda biraz kısalır: altta ARCADE butonlarına yer açılsın)
	var compact = ScreenUtil.viewport_height(self) < MENU_TALL_H
	var hero_names = ["CYBORG", "PINK", "SHADOW", "MECH", "BLAZE", "POLARIS", "FERRO"]
	var hero_colors = [Color(0.0, 0.83, 1.0), Color(1.0, 0.4, 0.7), Color(0.6, 0.1, 0.9), Color(0.5, 1.0, 0.1), Color(1.0, 0.45, 0.05), Color(0.72, 0.42, 1.0), Color(1.0, 0.78, 0.2)]
	# BLAZE, POLARIS ve FERRO level ile değil, 3'er ödüllü reklamla açılır
	var hero_locked = [false, false, max_lvl < 5, max_lvl < 10,
		not HeroManager.is_ad_hero_unlocked(HeroManager.BLAZE_ID), not HeroManager.is_ad_hero_unlocked(HeroManager.POLARIS_ID),
		not HeroManager.is_ad_hero_unlocked(HeroManager.FERRO_ID)]
	var hero_count = hero_names.size()
	# İki sıra: üstte 4 kahraman, altta reklamla açılan 3 kahraman ortalı
	var hero_y = 404.0 if compact else 414.0
	var card_w = 104.0
	var card_h = 94.0 if compact else 106.0
	var gap = 8.0
	var row_gap = 8.0
	var per_row = [4, 3]

	for i in hero_count:
		var row = 0 if i < per_row[0] else 1
		var col_i = i if row == 0 else i - per_row[0]
		var n_in_row = per_row[row]
		var row_x = (480 - (card_w * n_in_row + gap * (n_in_row - 1))) / 2
		var cx = row_x + col_i * (card_w + gap)
		var cy = hero_y + row * (card_h + row_gap)
		var is_locked = hero_locked[i]
		var is_sel = HeroManager.get_hero() == i and not is_locked

		var hbg = ColorRect.new()
		hbg.name = "HeroBg%d" % i
		hbg.size = Vector2(card_w, card_h)
		hbg.position = Vector2(cx, cy)
		if is_locked:
			hbg.color = Color(0.08, 0.06, 0.1, 1.0)
		else:
			hbg.color = Color(hero_colors[i].r*0.15, hero_colors[i].g*0.1, hero_colors[i].b*0.2, 1.0) if is_sel else Color(0.04, 0.03, 0.1, 1.0)
		ui.add_child(hbg)

		var hframe = ColorRect.new()
		hframe.name = "HeroFrame%d" % i
		hframe.size = Vector2(card_w, 4)
		hframe.position = Vector2(cx, cy)
		hframe.color = Color(0.3, 0.3, 0.35, 0.5) if is_locked else (hero_colors[i] if is_sel else Color(0.2, 0.2, 0.3, 0.5))
		ui.add_child(hframe)

		var hbot = ColorRect.new()
		hbot.name = "HeroBotLine%d" % i
		hbot.size = Vector2(card_w, 3)
		hbot.position = Vector2(cx, cy + card_h - 3)
		hbot.color = Color(0.3, 0.3, 0.35, 0.5) if is_locked else (hero_colors[i] if is_sel else Color(0.2, 0.2, 0.3, 0.5))
		ui.add_child(hbot)

		var hvis = Node2D.new()
		if HeroManager.is_ad_hero(i):
			# Reklamla açılan kahramanların önizlemesi oyundaki çizimin kendisi (ayrı kopya tutmamak için)
			hvis.set_script(load("res://scripts/PlayerVisual.gd"))
			hvis.preview_hero = i
		else:
			hvis.set_script(_get_hero_preview_script(i))
		hvis.position = Vector2(cx + card_w / 2, cy + card_h * 0.47)
		if is_locked:
			# reklamla açılanlar "vitrinde": kilitliyken de seçilebilir görünsün
			hvis.modulate = Color(0.6, 0.6, 0.65, 0.85) if HeroManager.is_ad_hero(i) else Color(0.3, 0.3, 0.3, 0.5)
		ui.add_child(hvis)

		if is_locked:
			# Kilit ikonu
			var lock_lbl = Label.new()
			lock_lbl.text = "🔒"
			lock_lbl.position = Vector2(cx + card_w/2 - 16, cy + (card_h * 0.1 if compact else card_h * 0.22))
			lock_lbl.add_theme_font_size_override("font_size", 28)
			ui.add_child(lock_lbl)
			var unlock_lbl = Label.new()
			unlock_lbl.size = Vector2(card_w, 20)
			unlock_lbl.position = Vector2(cx, cy + card_h - 46)
			unlock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			unlock_lbl.add_theme_font_size_override("font_size", 11)
			if HeroManager.is_ad_hero(i):
				unlock_lbl.text = Lang.t("🎬 %d/%d ADS") % [HeroManager.ads_watched(i), HeroManager.ads_required(i)]
				unlock_lbl.add_theme_color_override("font_color", hero_colors[i].lightened(0.25))
				# Dokunulabilir olduğunu belli etmek için kart çerçevesi kahramanın renginde
				hframe.color = Color(hero_colors[i].r, hero_colors[i].g, hero_colors[i].b, 0.7)
				hbot.color = Color(hero_colors[i].r, hero_colors[i].g, hero_colors[i].b, 0.7)
				if i == HeroManager.FERRO_ID:
					# En yeni kahraman: açılana kadar köşede "NEW" rozeti
					var badge_bg = ColorRect.new()
					badge_bg.size = Vector2(34, 15)
					badge_bg.position = Vector2(cx + 4, cy + 7)
					badge_bg.color = hero_colors[i]
					ui.add_child(badge_bg)
					var badge = Label.new()
					badge.text = "NEW"
					badge.size = Vector2(34, 15)
					badge.position = Vector2(cx + 4, cy + 6)
					badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
					badge.add_theme_font_override("font", UIFont.title(1))
					badge.add_theme_font_size_override("font_size", 9)
					badge.add_theme_color_override("font_color", Color(0.12, 0.07, 0.0))
					ui.add_child(badge)
			else:
				unlock_lbl.text = "Reach Lvl 5" if i == 2 else "Reach Lvl 10"
				unlock_lbl.add_theme_color_override("font_color", Color(0.5, 0.4, 0.6, 0.8))
			ui.add_child(unlock_lbl)

		var hlbl = Label.new()
		hlbl.name = "HeroLbl%d" % i
		hlbl.text = hero_names[i]
		hlbl.size = Vector2(card_w, 24)
		hlbl.position = Vector2(cx, cy + card_h - 24)
		hlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hlbl.add_theme_font_override("font", UIFont.title(1))
		hlbl.add_theme_font_size_override("font_size", 11)
		hlbl.add_theme_color_override("font_color",
			Color(0.35, 0.3, 0.4, 0.6) if is_locked else (hero_colors[i] if is_sel else Color(0.45, 0.45, 0.6)))
		ui.add_child(hlbl)

		if not is_locked:
			var check = Label.new()
			check.name = "HeroCheck%d" % i
			check.text = "✓" if is_sel else ""
			check.size = Vector2(24, 24)
			check.position = Vector2(cx + card_w - 22, cy + 5)
			check.add_theme_font_size_override("font_size", 14)
			check.add_theme_color_override("font_color", hero_colors[i])
			ui.add_child(check)

		var hbtn = Button.new()
		hbtn.size = Vector2(card_w, card_h)
		hbtn.position = Vector2(cx, cy)
		hbtn.flat = true
		hbtn.text = ""
		var hero_idx = i
		var locked = is_locked
		hbtn.pressed.connect(func():
			if locked:
				if HeroManager.is_ad_hero(hero_idx):
					_show_ad_unlock(ui, hero_idx, hero_colors[hero_idx])
				return
			HeroManager.save_hero(hero_idx)
			HeroManager.selected_hero = hero_idx
			for j in hero_count:
				if hero_locked[j]:
					continue
				var sel = j == hero_idx
				var bg2 = ui.get_node_or_null("HeroBg%d" % j)
				if bg2: bg2.color = Color(hero_colors[j].r*0.15, hero_colors[j].g*0.1, hero_colors[j].b*0.2, 1.0) if sel else Color(0.04, 0.03, 0.1, 1.0)
				var fr2 = ui.get_node_or_null("HeroFrame%d" % j)
				if fr2: fr2.color = hero_colors[j] if sel else Color(0.2, 0.2, 0.3, 0.5)
				var fb2 = ui.get_node_or_null("HeroBotLine%d" % j)
				if fb2: fb2.color = hero_colors[j] if sel else Color(0.2, 0.2, 0.3, 0.5)
				var lb2 = ui.get_node_or_null("HeroLbl%d" % j)
				if lb2: lb2.add_theme_color_override("font_color", hero_colors[j] if sel else Color(0.45, 0.45, 0.6))
				var ck2 = ui.get_node_or_null("HeroCheck%d" % j)
				if ck2: ck2.text = "✓" if sel else ""
		)
		ui.add_child(hbtn)

	# ── PLAY / CONTINUE ──
	# Geri dönen oyuncu kaldığı en yüksek level'den devam eder; Level 1 için küçük NEW GAME
	var play_y = hero_y + card_h * 2 + row_gap + 12
	var can_continue = max_lvl > 1
	var btn_panel = ColorRect.new()
	btn_panel.size = Vector2(300, 72)
	btn_panel.position = Vector2(90, play_y)
	btn_panel.color = Color(0.0, 0.12, 0.3, 1.0)
	ui.add_child(btn_panel)
	var left_line = ColorRect.new()
	left_line.size = Vector2(4, 72)
	left_line.position = Vector2(90, play_y)
	left_line.color = Color(0.0, 0.85, 1.0, 1.0)
	ui.add_child(left_line)
	var top_line2 = ColorRect.new()
	top_line2.size = Vector2(300, 2)
	top_line2.position = Vector2(90, play_y)
	top_line2.color = Color(0.0, 0.85, 1.0, 0.6)
	ui.add_child(top_line2)
	var bot_line2 = ColorRect.new()
	bot_line2.size = Vector2(300, 3)
	bot_line2.position = Vector2(90, play_y + 72)
	bot_line2.color = Color(0.0, 0.85, 1.0, 1.0)
	ui.add_child(bot_line2)
	play_btn = Button.new()
	play_btn.text = "▶ CONTINUE" if can_continue else "▶  PLAY"
	play_btn.size = Vector2(300, 72)
	play_btn.position = Vector2(90, play_y)
	play_btn.flat = true
	play_btn.focus_mode = Control.FOCUS_NONE
	play_btn.add_theme_font_override("font", UIFont.title(2))
	play_btn.add_theme_font_size_override("font_size", 26 if can_continue else 30)
	play_btn.add_theme_color_override("font_color", Color(0.0, 0.9, 1.0, 1.0))
	play_btn.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0, 1.0))
	if can_continue:
		var lvl_n = max_lvl
		play_btn.pressed.connect(func(): LevelTransition.flash_and_load("res://scenes/Level%d.tscn" % lvl_n))
	else:
		play_btn.pressed.connect(_on_play)
	ui.add_child(play_btn)
	if can_continue:
		var lvl_tag = Label.new()
		lvl_tag.text = Lang.t("LEVEL %d") % max_lvl
		lvl_tag.position = Vector2(90, play_y + 50)
		lvl_tag.size = Vector2(292, 18)
		lvl_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		lvl_tag.add_theme_font_override("font", UIFont.title(2))
		lvl_tag.add_theme_font_size_override("font_size", 11)
		lvl_tag.add_theme_color_override("font_color", Color(0.5, 0.85, 1.0, 0.8))
		lvl_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ui.add_child(lvl_tag)
		var new_btn = Button.new()
		new_btn.text = "↺  NEW GAME"
		new_btn.size = Vector2(200, 40)
		new_btn.position = Vector2(140, play_y + (192 if compact else 206))
		new_btn.flat = true
		new_btn.focus_mode = Control.FOCUS_NONE
		new_btn.add_theme_font_override("font", UIFont.title(2))
		new_btn.add_theme_font_size_override("font_size", 13)
		new_btn.add_theme_color_override("font_color", Color(0.62, 0.68, 0.9, 0.9))
		new_btn.add_theme_color_override("font_hover_color", Color(1, 1, 1))
		new_btn.pressed.connect(_on_play)
		ui.add_child(new_btn)

	# İki ARCADE oyunu tek dokunuşla: CONTINUE'nun altında, aynı yükseklikte yan yana
	var arc_h = 62.0 if compact else 72.0
	_arcade_button(ui, "dash", Vector2(90, play_y + 80), Vector2(146, arc_h))
	_arcade_button(ui, "vortex", Vector2(244, play_y + 80), Vector2(146, arc_h))
	_build_mode_buttons(ui, play_y + 80 + arc_h + 8, max_lvl)

	# ── Uzun ekran: içerik ortalanır, üst butonlar en üstte (çentik payıyla) kalır ──
	var vh_now = ScreenUtil.viewport_height(self)
	ScreenUtil.shift_children(ui, 0.0 if compact else max(0.0, (vh_now - MENU_TALL_H) / 2.0), top_bar)
	var safe_top = ScreenUtil.safe_top(self)
	for n in top_bar:
		n.position.y += safe_top

	if _reopen_settings:
		_reopen_settings = false
		_show_settings(ui)
		return
	# ── Onboarding (sadece ilk açılışta); sonraki açılışlarda günlük ödül ──
	_show_onboarding_if_needed(ui)
	if FileAccess.file_exists("user://onboarding_done.dat") and Progress.daily_reward_state()["available"]:
		get_tree().create_timer(0.5).timeout.connect(func(): _show_daily_reward(ui))

func _show_onboarding_if_needed(ui: CanvasLayer):
	if FileAccess.file_exists("user://onboarding_done.dat"):
		return
	_show_onboarding(ui)

func _show_onboarding(ui: CanvasLayer):
	var overlay = ColorRect.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.color = Color(0.0, 0.0, 0.0, 0.96)
	overlay.name = "OnboardingOverlay"
	ui.add_child(overlay)

	var current_page = [0]
	var total_pages = 4

	var page_node = Node2D.new()
	page_node.name = "PageNode"
	overlay.add_child(page_node)

	var page_titles = [
		"TAP & HOLD to attract",
		"Hero follows the magnet!",
		"Reach the EXIT door!",
		"Collect 5 coins = +1 Life!"
	]
	var page_subs = [
		"Touch any magnet to activate it.\nYour hero will fly towards it.",
		"Switch between magnets\nto navigate through obstacles.",
		"Guide your hero into\nthe glowing portal to win!",
		"Every 5 coins you collect\ngives you an extra life!"
	]

	# Nokta indikatörleri
	var dots: Array = []
	for i in total_pages:
		var dot = ColorRect.new()
		dot.size = Vector2(10, 10)
		dot.position = Vector2(240 - (total_pages * 14) / 2 + i * 18, 756)
		dot.color = Color(1, 1, 1, 1) if i == 0 else Color(0.35, 0.35, 0.4, 0.8)
		overlay.add_child(dot)
		dots.append(dot)

	# SKIP butonu
	var skip_bg = ColorRect.new()
	skip_bg.size = Vector2(100, 40)
	skip_bg.position = Vector2(366, 14)
	skip_bg.color = Color(0.12, 0.12, 0.18, 0.9)
	overlay.add_child(skip_bg)
	var skip_btn = Button.new()
	skip_btn.text = "SKIP ▶▶"
	skip_btn.size = Vector2(100, 40)
	skip_btn.position = Vector2(366, 14)
	skip_btn.flat = true
	skip_btn.add_theme_font_size_override("font_size", 14)
	skip_btn.add_theme_color_override("font_color", Color(0.6, 0.6, 0.65))
	overlay.add_child(skip_btn)

	# NEXT butonu
	var next_bg = Node2D.new()
	next_bg.name = "NextBg"
	next_bg.set_script(_get_ob_panel_script(Color(0.0, 0.85, 1.0), 200, 56))
	next_bg.position = Vector2(140, 778)
	overlay.add_child(next_bg)
	var next_btn = Button.new()
	next_btn.name = "NextBtn"
	next_btn.size = Vector2(200, 56)
	next_btn.position = Vector2(140, 778)
	next_btn.flat = true
	next_btn.text = "NEXT  ▶"
	next_btn.add_theme_font_size_override("font_size", 20)
	next_btn.add_theme_color_override("font_color", Color(0.3, 0.9, 1.0))
	overlay.add_child(next_btn)

	var finish_ob = func():
		var f = FileAccess.open("user://onboarding_done.dat", FileAccess.WRITE)
		if f:
			f.store_8(1)
			f.close()
		var tw = overlay.create_tween()
		tw.tween_property(overlay, "modulate:a", 0.0, 0.3)
		tw.tween_callback(overlay.queue_free)

	var show_page = func(page: int):
		for c in page_node.get_children():
			c.queue_free()
		for i in dots.size():
			dots[i].color = Color(1, 1, 1, 1) if i == page else Color(0.35, 0.35, 0.4, 0.8)

		# Animasyon
		var anim = Node2D.new()
		anim.set_script(_get_ob_anim_script(page))
		anim.position = Vector2(240, 320)
		page_node.add_child(anim)

		# Başlık
		var tlbl = Label.new()
		tlbl.text = page_titles[page]
		tlbl.size = Vector2(420, 50)
		tlbl.position = Vector2(30, 530)
		tlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tlbl.add_theme_font_size_override("font_size", 26)
		tlbl.add_theme_color_override("font_color", Color(0.0, 0.9, 1.0))
		tlbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.4, 0.8, 0.8))
		tlbl.add_theme_constant_override("shadow_outline_size", 8)
		page_node.add_child(tlbl)

		# Alt açıklama
		var slbl = Label.new()
		slbl.text = page_subs[page]
		slbl.size = Vector2(400, 80)
		slbl.position = Vector2(40, 590)
		slbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		slbl.add_theme_font_size_override("font_size", 17)
		slbl.add_theme_color_override("font_color", Color(0.65, 0.75, 0.85, 0.9))
		page_node.add_child(slbl)

		# NEXT / START güncelle
		var nb = overlay.get_node_or_null("NextBtn")
		if nb:
			nb.text = "LET'S GO  ▶" if page == total_pages - 1 else "NEXT  ▶"

	ScreenUtil.shift_children(overlay, ScreenUtil.center_offset(self), [skip_bg, skip_btn])
	var ob_top = ScreenUtil.safe_top(self)
	skip_bg.position.y += ob_top
	skip_btn.position.y += ob_top

	show_page.call(0)

	skip_btn.pressed.connect(func(): finish_ob.call())
	next_btn.pressed.connect(func():
		if current_page[0] < total_pages - 1:
			current_page[0] += 1
			show_page.call(current_page[0])
		else:
			finish_ob.call()
	)

func _get_ob_panel_script(accent: Color, w: float, h: float) -> GDScript:
	var s = GDScript.new()
	var r = accent.r; var g = accent.g; var b = accent.b
	s.source_code = """
extends Node2D
var time: float = 0.0
func _process(delta):
	time += delta
	queue_redraw()
func _draw():
	var accent = Color(%f, %f, %f, 1.0)
	var pulse = 0.6 + sin(time * 2.0) * 0.25
	var w = %f; var h = %f
	draw_rect(Rect2(0,0,w,h), Color(0.04,0.05,0.1,0.92))
	draw_rect(Rect2(0,0,w,h), Color(accent.r,accent.g,accent.b,0.07))
	for cx in [3.0, w-3.0]:
		for cy in [3.0, h-3.0]:
			draw_circle(Vector2(cx,cy), 1.4, Color(accent.r,accent.g,accent.b,0.7))
	draw_rect(Rect2(0,0,w,2), Color(accent.r,accent.g,accent.b,0.5+pulse*0.3))
	draw_rect(Rect2(0,h-2,w,2), Color(accent.r,accent.g,accent.b,0.25))
	draw_rect(Rect2(0,0,2,h), Color(accent.r,accent.g,accent.b,0.4))
	draw_rect(Rect2(w-2,0,2,h), Color(accent.r,accent.g,accent.b,0.4))
""" % [r, g, b, w, h]
	s.reload()
	return s

func _get_ob_anim_script(page: int) -> GDScript:
	var s = GDScript.new()
	var p = page
	s.source_code = """
extends Node2D
var time: float = 0.0
var magnet_vis: Node2D = null
var player_vis: Node2D = null
var exit_vis: Node2D = null

func _ready():
	var page = %d
	if page == 0:
		# Gerçek magnet görseli
		magnet_vis = Node2D.new()
		magnet_vis.set_script(load("res://scripts/MagnetVisual.gd"))
		magnet_vis.set_meta("level_color", Color(0.0, 0.7, 1.0))
		magnet_vis.position = Vector2(0, -80)
		magnet_vis.scale = Vector2(1.8, 1.8)
		add_child(magnet_vis)
		# Gerçek hero görseli
		player_vis = Node2D.new()
		player_vis.set_script(load("res://scripts/PlayerVisual.gd"))
		player_vis.position = Vector2(0, 100)
		player_vis.scale = Vector2(1.5, 1.5)
		add_child(player_vis)
	elif page == 1:
		# Sol magnet
		var mag_l = Node2D.new()
		mag_l.set_script(load("res://scripts/MagnetVisual.gd"))
		mag_l.set_meta("level_color", Color(0.0, 0.7, 1.0))
		mag_l.position = Vector2(-120, -60)
		mag_l.scale = Vector2(1.3, 1.3)
		add_child(mag_l)
		# Sağ magnet
		var mag_r = Node2D.new()
		mag_r.set_script(load("res://scripts/MagnetVisual.gd"))
		mag_r.set_meta("level_color", Color(0.8, 0.3, 1.0))
		mag_r.position = Vector2(120, -60)
		mag_r.scale = Vector2(1.3, 1.3)
		add_child(mag_r)
		# Hero
		player_vis = Node2D.new()
		player_vis.set_script(load("res://scripts/PlayerVisual.gd"))
		player_vis.position = Vector2(0, 80)
		player_vis.scale = Vector2(1.5, 1.5)
		add_child(player_vis)
	elif page == 2:
		# Gerçek exit portal
		exit_vis = Node2D.new()
		exit_vis.set_script(load("res://scripts/ExitVisual.gd"))
		exit_vis.position = Vector2(0, -60)
		exit_vis.scale = Vector2(1.4, 1.4)
		add_child(exit_vis)
		# Hero
		player_vis = Node2D.new()
		player_vis.set_script(load("res://scripts/PlayerVisual.gd"))
		player_vis.position = Vector2(0, 100)
		player_vis.scale = Vector2(1.5, 1.5)
		add_child(player_vis)

func _process(delta):
	time += delta
	queue_redraw()
	var page = %d
	if page == 0 and player_vis and is_instance_valid(player_vis):
		# Hero yukarı doğru sallanıyor
		player_vis.position.y = 100 - sin(time * 1.5) * 20
	elif page == 1 and player_vis and is_instance_valid(player_vis):
		# Hero iki magnet arasında gidip geliyor
		player_vis.position.x = sin(time * 0.8) * 80
		player_vis.position.y = 80 - abs(sin(time * 0.8)) * 40
	elif page == 2 and player_vis and is_instance_valid(player_vis):
		# Hero portala yaklaşıyor ve küçülüyor
		var ep = (sin(time * 0.9) + 1.0) / 2.0
		player_vis.position.y = 100 - ep * 140
		player_vis.scale = Vector2(1.5 - ep * 1.0, 1.5 - ep * 1.0)
		player_vis.modulate.a = 1.0 - ep * 0.8

func _draw():
	var page = %d
	var gold = Color(1.0, 0.8, 0.0)
	var cyan = Color(0.0, 0.85, 1.0)
	var pulse = 0.5 + sin(time * 2.0) * 0.5
	if page == 0:
		# Parmak dokunma ikonu
		var fy = 115 + sin(time * 2.5) * 6
		draw_circle(Vector2(80, fy), 16, Color(0.9, 0.78, 0.65, 0.9))
		draw_circle(Vector2(80, fy), 10, Color(1.0, 0.88, 0.75, 0.9))
		draw_circle(Vector2(80, fy), 22, Color(1.0, 1.0, 1.0, 0.18 * pulse))
		# Çekim oku (yukarı)
		var ay = 50 - sin(time * 2.0) * 10
		draw_line(Vector2(0, ay + 20), Vector2(0, ay), Color(gold.r, gold.g, gold.b, 0.9), 3.0)
		draw_line(Vector2(-8, ay + 12), Vector2(0, ay), Color(gold.r, gold.g, gold.b, 0.9), 3.0)
		draw_line(Vector2(8, ay + 12), Vector2(0, ay), Color(gold.r, gold.g, gold.b, 0.9), 3.0)
	elif page == 1:
		# Yön okları
		var ax = sin(time * 0.8) * 80
		var active_side = 1 if ax > 0 else -1
		for i in 3:
			var oy = -10 + i * 16
			var ox = active_side * (30 + i * 10)
			draw_line(Vector2(ox, oy), Vector2(ox + active_side * 14, oy), Color(gold.r, gold.g, gold.b, 0.7), 2.0)
			draw_line(Vector2(ox + active_side * 14, oy), Vector2(ox + active_side * 8, oy - 6), Color(gold.r, gold.g, gold.b, 0.7), 2.0)
			draw_line(Vector2(ox + active_side * 14, oy), Vector2(ox + active_side * 8, oy + 6), Color(gold.r, gold.g, gold.b, 0.7), 2.0)
	elif page == 3:
		# 5 coin = 1 can animasyonu
		# Üstte 5 coin yan yana
		var coin_collected = int(fmod(time * 1.2, 6.0))  # sırayla toplanan coin sayısı
		for i in 5:
			var cx2 = -90 + i * 45
			var cy2 = -90.0
			var collected = i < coin_collected
			# Coin dairesi
			var coin_pulse = 0.7 + sin(time * 3.0 + i * 0.8) * 0.3
			if collected:
				draw_circle(Vector2(cx2, cy2), 18, Color(gold.r, gold.g, gold.b, 0.9))
				draw_circle(Vector2(cx2, cy2), 12, Color(1.0, 0.95, 0.4, 0.9))
				draw_circle(Vector2(cx2, cy2), 6, Color(1.0, 1.0, 0.7, 0.9))
				# Üstüne tik
				draw_line(Vector2(cx2-5, cy2), Vector2(cx2-1, cy2+6), Color(0.3,0.2,0.0,1.0), 2.5)
				draw_line(Vector2(cx2-1, cy2+6), Vector2(cx2+6, cy2-5), Color(0.3,0.2,0.0,1.0), 2.5)
			else:
				draw_circle(Vector2(cx2, cy2), 18, Color(gold.r, gold.g, gold.b, 0.25))
				draw_circle(Vector2(cx2, cy2), 12, Color(gold.r, gold.g, gold.b, 0.15))
				# $ sembolü
				draw_line(Vector2(cx2, cy2-6), Vector2(cx2, cy2+6), Color(gold.r,gold.g,gold.b,0.5*coin_pulse), 1.5)

		# Ok aşağıya (5 coin → can)
		if coin_collected >= 5:
			var arr_pulse = 0.5 + sin(time * 4.0) * 0.5
			draw_line(Vector2(0, -55), Vector2(0, -20), Color(gold.r, gold.g, gold.b, arr_pulse), 3.0)
			draw_line(Vector2(-8, -28), Vector2(0, -20), Color(gold.r, gold.g, gold.b, arr_pulse), 3.0)
			draw_line(Vector2(8, -28), Vector2(0, -20), Color(gold.r, gold.g, gold.b, arr_pulse), 3.0)

		# Altta can gösterimi (kalpler)
		var base_lives = 3
		var bonus = 1 if coin_collected >= 5 else 0
		for i in 5:
			var hx = -90 + i * 45
			var hy = 30.0
			var has_life = i < base_lives + bonus
			var is_new = i == base_lives and bonus == 1
			# Kalp şekli
			if has_life:
				var hp = 0.7 + sin(time * 2.0 + i) * 0.3 if is_new else 0.85
				var hcol = Color(1.0, 0.3, 0.4, hp) if is_new else Color(1.0, 0.25, 0.35, 0.85)
				# Kalp - iki daire + üçgen
				draw_circle(Vector2(hx - 5, hy - 4), 8, hcol)
				draw_circle(Vector2(hx + 5, hy - 4), 8, hcol)
				var heart = PackedVector2Array([Vector2(hx-13,hy-4), Vector2(hx,hy+10), Vector2(hx+13,hy-4)])
				draw_colored_polygon(heart, hcol)
				if is_new:
					draw_circle(Vector2(hx, hy), 20, Color(1.0, 0.3, 0.4, 0.15 + sin(time*3.0)*0.1))
					# +1 yazısı efekti
					var plus_y = hy - 30 - sin(time*2.0)*5
					draw_line(Vector2(hx, plus_y-6), Vector2(hx, plus_y+6), Color(1.0,0.3,0.4,0.9), 2.5)
					draw_line(Vector2(hx-6, plus_y), Vector2(hx+6, plus_y), Color(1.0,0.3,0.4,0.9), 2.5)
			else:
				draw_circle(Vector2(hx - 5, hy - 4), 8, Color(0.4,0.3,0.3,0.35))
				draw_circle(Vector2(hx + 5, hy - 4), 8, Color(0.4,0.3,0.3,0.35))
				var heart2 = PackedVector2Array([Vector2(hx-13,hy-4), Vector2(hx,hy+10), Vector2(hx+13,hy-4)])
				draw_colored_polygon(heart2, Color(0.4,0.3,0.3,0.35))
""" % [p, p, p]
	s.reload()
	return s
func _update_sound_btn():
	var ui = get_node_or_null("UI")
	if not ui:
		return
	var vis = ui.get_node_or_null("SoundVis")
	if vis and vis.has_method("setup"):
		vis.setup(SoundManager.is_on())
	var lbl = ui.get_node_or_null("SoundLbl")
	if lbl:
		if SoundManager.is_on():
			lbl.text = "SOUND ON"
			lbl.add_theme_color_override("font_color", Color(0.0, 0.85, 1.0, 1.0))
		else:
			lbl.text = "SOUND OFF"
			lbl.add_theme_color_override("font_color", Color(0.6, 0.3, 0.3, 0.8))

func _on_sound_toggle():
	SoundManager.toggle()
	_update_sound_btn()
	if music_player:
		if SoundManager.is_on():
			music_player.play()
		else:
			music_player.stop()

func _process(delta):
	time += delta
	if is_instance_valid(play_btn):
		var glow = 0.85 + sin(time * 3.0) * 0.15
		play_btn.add_theme_color_override("font_color", Color(0.0, glow, 1.0, 1.0))
	if is_instance_valid(title_lbl):
		var s = 1.0 + sin(time * 1.8) * 0.018
		title_lbl.scale = Vector2(s, s)
		title_lbl.pivot_offset = Vector2(240, 36)

# Reklamla açılan kahramanın (BLAZE, POLARIS, FERRO) kilit açma penceresi: 3 ödüllü reklam, her biri
# ayrı ayrı oyuncunun isteğiyle izlenir. İlerleme her ödülde kaydedilir; pencere kapatılsa da kaybolmaz.
func _show_ad_unlock(ui: CanvasLayer, hid: int, accent: Color):
	var required = HeroManager.ads_required(hid)
	var hname = HeroManager.AD_HEROES[hid]["name"]
	var ga_name = HeroManager.HERO_NAMES[hid]
	var icon = {HeroManager.BLAZE_ID: "🔥", HeroManager.POLARIS_ID: "🧲", HeroManager.FERRO_ID: "💧"}.get(hid, "🎬")
	var blurb = {HeroManager.BLAZE_ID: "Crimson armor, a crest of flames\nand jet boots that roar to life.",
		HeroManager.POLARIS_ID: "Living magnetic field: hovers on\nits own field, compass in its heart.",
		HeroManager.FERRO_ID: "A living drop of liquid metal.\nIt spikes up at every magnet!"}.get(hid, "")

	var overlay = ColorRect.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.color = Color(0.0, 0.0, 0.0, 0.9)
	ui.add_child(overlay)

	var box = ColorRect.new()
	box.size = Vector2(360, 470)
	box.position = Vector2(60, 190)
	box.color = Color(accent.r * 0.07, accent.g * 0.05, accent.b * 0.08 + 0.02, 0.98)
	overlay.add_child(box)
	var box_top = ColorRect.new()
	box_top.size = Vector2(360, 3)
	box_top.position = Vector2(60, 190)
	box_top.color = accent
	overlay.add_child(box_top)

	var title = Label.new()
	title.text = Lang.t("%s UNLOCK %s") % [icon, hname]
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position.y = 206
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", accent.lightened(0.25))
	title.add_theme_color_override("font_shadow_color", Color(accent.r * 0.4, accent.g * 0.3, accent.b * 0.4, 0.8))
	title.add_theme_constant_override("shadow_outline_size", 8)
	overlay.add_child(title)

	var preview = Node2D.new()
	preview.set_script(load("res://scripts/PlayerVisual.gd"))
	preview.preview_hero = hid
	preview.position = Vector2(240, 318)
	preview.scale = Vector2(2.0, 2.0)
	overlay.add_child(preview)

	var desc = Label.new()
	desc.text = Lang.t("%s
Watch %d short ads to unlock %s forever!") % [Lang.t(blurb), required, hname]
	desc.set_anchors_preset(Control.PRESET_TOP_WIDE)
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.position.y = 390
	desc.add_theme_font_size_override("font_size", 15)
	desc.add_theme_color_override("font_color", Color(0.85, 0.8, 0.8))
	overlay.add_child(desc)

	# 3 parçalı ilerleme çubuğu
	var seg_w = 92.0
	var seg_gap = 10.0
	var seg_x = 240.0 - (seg_w * required + seg_gap * (required - 1)) / 2.0
	var segments: Array = []
	for k in required:
		var seg = ColorRect.new()
		seg.size = Vector2(seg_w, 14)
		seg.position = Vector2(seg_x + k * (seg_w + seg_gap), 466)
		overlay.add_child(seg)
		segments.append(seg)

	var prog_lbl = Label.new()
	prog_lbl.set_anchors_preset(Control.PRESET_TOP_WIDE)
	prog_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prog_lbl.position.y = 484
	prog_lbl.add_theme_font_size_override("font_size", 16)
	prog_lbl.add_theme_color_override("font_color", Color(1.0, 0.7, 0.3))
	overlay.add_child(prog_lbl)

	var status = Label.new()
	status.set_anchors_preset(Control.PRESET_TOP_WIDE)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.position.y = 510
	status.add_theme_font_size_override("font_size", 14)
	status.add_theme_color_override("font_color", Color(0.75, 0.75, 0.85, 0.9))
	overlay.add_child(status)

	var watch_bg = ColorRect.new()
	watch_bg.size = Vector2(280, 60)
	watch_bg.position = Vector2(100, 538)
	watch_bg.color = Color(accent.r * 0.5, accent.g * 0.4, accent.b * 0.5, 1.0)
	overlay.add_child(watch_bg)
	var watch_btn = Button.new()
	watch_btn.size = Vector2(280, 60)
	watch_btn.position = Vector2(100, 538)
	watch_btn.flat = true
	watch_btn.add_theme_font_size_override("font_size", 22)
	watch_btn.add_theme_color_override("font_color", accent.lightened(0.55))
	overlay.add_child(watch_btn)

	var close_btn = Button.new()
	close_btn.text = "✕  CLOSE"
	close_btn.size = Vector2(160, 44)
	close_btn.position = Vector2(160, 608)
	close_btn.flat = true
	close_btn.add_theme_font_size_override("font_size", 16)
	close_btn.add_theme_color_override("font_color", Color(0.6, 0.55, 0.6))
	close_btn.pressed.connect(func(): overlay.queue_free())
	overlay.add_child(close_btn)

	var refresh = func():
		var done = HeroManager.ads_watched(hid)
		for k in segments.size():
			segments[k].color = accent if k < done else Color(0.25, 0.15, 0.15, 1.0)
		prog_lbl.text = "%d / %d" % [done, required]
		watch_btn.text = Lang.t("🎬  WATCH AD  (%d/%d)") % [min(done + 1, required), required]

	watch_btn.pressed.connect(func():
		if not AdManager.is_rewarded_ad_ready():
			status.text = "Ad is loading… try again in a moment"
			AdManager.show_rewarded_ad(func(_earned: bool): pass)  # yüklemeyi tetikler
			return
		watch_btn.disabled = true
		status.text = ""
		AdManager.show_rewarded_ad(func(earned: bool):
			# İlerleme pencere kapatılmış olsa bile kaydedilir
			if earned:
				HeroManager.add_ad_view(hid)
				AnalyticsManager.design_event("HeroUnlock:%s:Ad%d" % [ga_name, HeroManager.ads_watched(hid)])
				if HeroManager.is_ad_hero_unlocked(hid):
					AnalyticsManager.design_event("HeroUnlock:%s:Unlocked" % ga_name)
					HeroManager.selected_hero = hid
					HeroManager.save_hero(hid)
					Progress.on_hero_unlocked()
			if not is_instance_valid(overlay):
				return
			watch_btn.disabled = false
			refresh.call()
			if HeroManager.is_ad_hero_unlocked(hid):
				status.text = Lang.t("%s %s UNLOCKED!") % [icon, hname]
				status.add_theme_color_override("font_color", Color(1.0, 0.8, 0.2))
				watch_btn.visible = false
				watch_bg.visible = false
				get_tree().create_timer(1.3).timeout.connect(func(): get_tree().reload_current_scene())
			elif earned:
				var left = required - HeroManager.ads_watched(hid)
				status.text = Lang.t("Nice! %d more to go") % left
			else:
				status.text = "Watch the whole ad to count it"
		)
	)

	refresh.call()
	ScreenUtil.shift_children(overlay, ScreenUtil.center_offset(self))

# Ödüller (Progress.AWARDS): açılanlar parlak + tarih, kilitliler soluk. Tamamen yerel.
func _show_awards(ui: CanvasLayer):
	var vh = ScreenUtil.viewport_height(self)
	var top = ScreenUtil.safe_top(self)
	var overlay = ColorRect.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.color = Color(0.0, 0.0, 0.02, 0.95)
	ui.add_child(overlay)
	var title = Label.new()
	title.text = "🏆 AWARDS"
	title.position = Vector2(0, 18 + top)
	title.size = Vector2(480, 40)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", UIFont.title(3))
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(1.0, 0.75, 0.9))
	title.add_theme_color_override("font_shadow_color", Color(0.6, 0.1, 0.4, 0.8))
	title.add_theme_constant_override("shadow_outline_size", 8)
	overlay.add_child(title)
	var sub = Label.new()
	var best = int(Progress.data["best_streak"])
	sub.text = Lang.t("%d / %d UNLOCKED   ·   BEST STREAK %d DAY%s") % [Progress.unlocked_count(), Progress.AWARDS.size(), best, Lang.plural(best, "S")]
	sub.position = Vector2(0, 60 + top)
	sub.size = Vector2(480, 20)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_override("font", UIFont.title(1))
	sub.add_theme_font_size_override("font_size", 11)
	sub.add_theme_color_override("font_color", Color(0.75, 0.75, 0.95, 0.9))
	overlay.add_child(sub)
	# Kendi dokunmatik kaydırıcımız (ScrollContainer satırların üstünden sürüklerken takılıyordu)
	var scroll = TouchScroll.new()
	scroll.position = Vector2(0, 92 + top)
	scroll.size = Vector2(480, vh - 92 - top - 66)
	overlay.add_child(scroll)
	var list = VBoxContainer.new()
	list.custom_minimum_size = Vector2(480, 0)
	list.size = Vector2(480, 0)
	list.add_theme_constant_override("separation", 8)
	scroll.content.add_child(list)
	for a in Progress.AWARDS:
		var got = Progress.is_unlocked(a["id"])
		var row = PanelContainer.new()
		var sb = StyleBoxFlat.new()
		sb.bg_color = Color(0.1, 0.08, 0.2, 0.95) if got else Color(0.06, 0.06, 0.1, 0.9)
		sb.border_color = Color(1.0, 0.7, 0.3, 0.7) if got else Color(0.25, 0.25, 0.35, 0.6)
		sb.border_width_left = 3
		sb.set_corner_radius_all(10)
		sb.content_margin_left = 14
		sb.content_margin_right = 14
		sb.content_margin_top = 8
		sb.content_margin_bottom = 8
		row.add_theme_stylebox_override("panel", sb)
		row.custom_minimum_size = Vector2(440, 0)
		var margin = MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 20)
		margin.add_theme_constant_override("margin_right", 20)
		margin.add_child(row)
		list.add_child(margin)
		var h = HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		row.add_child(h)
		var icon = Label.new()
		icon.text = a["icon"] if got else "🔒"
		icon.add_theme_font_size_override("font_size", 26)
		if not got:
			icon.modulate = Color(1, 1, 1, 0.45)
		h.add_child(icon)
		var col = VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 0)
		h.add_child(col)
		var t = Label.new()
		t.text = a["title"]
		t.add_theme_font_override("font", UIFont.title(1))
		t.add_theme_font_size_override("font_size", 14)
		t.add_theme_color_override("font_color", Color(1, 1, 1) if got else Color(0.6, 0.6, 0.72))
		col.add_child(t)
		var d = Label.new()
		d.text = a["desc"]
		d.add_theme_font_size_override("font_size", 13)
		d.add_theme_color_override("font_color", Color(0.75, 0.78, 0.95, 0.9) if got else Color(0.45, 0.45, 0.55))
		col.add_child(d)
		if got:
			var date = Label.new()
			date.text = str(Progress.data["awards"][a["id"]]).substr(5, 5)
			date.add_theme_font_size_override("font_size", 11)
			date.add_theme_color_override("font_color", Color(1.0, 0.75, 0.4, 0.8))
			h.add_child(date)
	scroll._ignore_input(list)
	var close_bg = ColorRect.new()
	close_bg.size = Vector2(200, 50)
	close_bg.position = Vector2(140, vh - 58)
	close_bg.color = Color(0.2, 0.05, 0.18, 1.0)
	overlay.add_child(close_bg)
	var close_btn = Button.new()
	close_btn.text = "✕  CLOSE"
	close_btn.size = Vector2(200, 50)
	close_btn.position = Vector2(140, vh - 58)
	close_btn.flat = true
	close_btn.add_theme_font_override("font", UIFont.title(2))
	close_btn.add_theme_font_size_override("font_size", 16)
	close_btn.add_theme_color_override("font_color", Color(1.0, 0.7, 0.9))
	close_btn.pressed.connect(func(): overlay.queue_free())
	overlay.add_child(close_btn)
	_add_play_games_button(overlay, vh, "🎮 PLAY GAMES", func(): PlayGames.show_achievements())

# ── Ayarlar ─────────────────────────────────────────────────────────────────
const POLICY_URL := "https://novazlabstudio.github.io/magnet_shift_policy/"

func _show_settings(ui: CanvasLayer) -> void:
	AnalyticsManager.design_event("Settings:Open")
	var p = _overlay_panel(ui, "⚙ SETTINGS", Color(0.75, 0.8, 1.0))
	var overlay: Control = p["overlay"]
	var top: float = p["top"]
	var y = 84.0 + top
	# Ses
	y = _settings_section(overlay, "SOUND", y)
	var snd = _settings_button(overlay, Vector2(40, y), Color(0.3, 0.9, 1.0), "", Callable())
	var snd_text = func(): snd.text = ("🔊  SOUND: ON" if SoundManager.is_on() else "🔇  SOUND: OFF")
	snd_text.call()
	snd.pressed.connect(func():
		_on_sound_toggle()
		snd_text.call())
	y += 76.0
	# Dil: seçince menü yeni dille yeniden kurulur, ayarlar açık kalır
	y = _settings_section(overlay, "LANGUAGE", y)
	var lx = 40.0
	for lc in Lang.SUPPORTED:
		var on = Lang.code == lc
		var lb = _settings_button(overlay, Vector2(lx, y), Color(0.4, 1.0, 0.6) if on else Color(0.55, 0.6, 0.8),
			("✓ " if on else "") + Lang.NAMES[lc], Callable())
		lb.size = Vector2(194, 52)
		lb.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		lb.pressed.connect(func():
			if Lang.code == lc:
				return
			Progress.data["lang"] = lc
			Progress._save()
			Lang.set_language(lc)
			AnalyticsManager.design_event("Lang:Set:%s" % lc)
			_reopen_settings = true
			_rebuild_menu())
		lx += 206.0
	y += 70.0
	# Oyuncu adı (çevrimiçi sıralama)
	y = _settings_section(overlay, "PLAYER NAME", y)
	var name_lbl = Label.new()
	name_lbl.position = Vector2(40, y)
	name_lbl.size = Vector2(400, 28)
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.add_theme_font_override("font", UIFont.title(1))
	name_lbl.add_theme_font_size_override("font_size", 18)
	name_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	name_lbl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # oyuncu adı çevrilmesin
	overlay.add_child(name_lbl)
	var online = Online.active and Online.registered()
	name_lbl.text = Online.player_name() if online else Lang.t("Offline")
	var rn = _settings_button(overlay, Vector2(40, y + 34), Color(1.0, 0.8, 0.3), "", Callable())
	var rn_text = func():
		rn.text = "✏️  CHANGE NAME" if not Online.rename_needs_ad() else "🎬  CHANGE NAME (WATCH AD)"
		name_lbl.text = Online.player_name() if Online.active and Online.registered() else Lang.t("Offline")
	rn_text.call()
	rn.visible = online
	var hint = Label.new()
	hint.position = Vector2(40, y + 96)
	hint.size = Vector2(400, 18)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_override("font", UIFont.title(1))
	hint.add_theme_font_size_override("font_size", 10)
	hint.add_theme_color_override("font_color", Color(0.6, 0.65, 0.85))
	hint.text = "This name is shown on the leaderboards" if online else "Connect to the internet to join the leaderboards"
	overlay.add_child(hint)
	var open_dialog = func():
		var d = NameDialog.new()
		d.closed.connect(func(_c): rn_text.call())
		overlay.add_child(d)
	rn.pressed.connect(func():
		if not Online.rename_needs_ad():
			open_dialog.call()
			return
		rn.disabled = true
		rn.text = "⏳ LOADING AD…"
		AdManager.show_rewarded_ad(func(earned: bool):
			if not is_instance_valid(rn):
				return
			rn.disabled = false
			if earned:
				Online.grant_rename_credit()
				AnalyticsManager.design_event("Online:RenameAd")
				open_dialog.call()
			rn_text.call()
			if not earned:
				rn.text = "Ad not ready · try again"))
	y += 136.0
	# Diğer
	y = _settings_section(overlay, "ABOUT", y)
	var pol = _settings_button(overlay, Vector2(40, y), Color(0.7, 0.75, 0.95), "🔒  PRIVACY POLICY", func(): OS.shell_open(POLICY_URL))
	pol.add_theme_font_size_override("font_size", 14)
	var ver = Label.new()
	ver.position = Vector2(40, y + 62)
	ver.size = Vector2(400, 18)
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ver.add_theme_font_override("font", UIFont.title(1))
	ver.add_theme_font_size_override("font_size", 10)
	ver.add_theme_color_override("font_color", Color(0.5, 0.55, 0.75))
	ver.text = "Magnet Shift v%s · novazlab" % str(ProjectSettings.get_setting("application/config/version", ""))
	overlay.add_child(ver)

func _settings_section(overlay: Control, text: String, y: float) -> float:
	var l = Label.new()
	l.text = text
	l.position = Vector2(40, y)
	l.size = Vector2(400, 18)
	l.add_theme_font_override("font", UIFont.title(3))
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", Color(0.6, 0.66, 0.9))
	overlay.add_child(l)
	var line = ColorRect.new()
	line.position = Vector2(40, y + 20)
	line.size = Vector2(400, 1)
	line.color = Color(1, 1, 1, 0.1)
	overlay.add_child(line)
	return y + 30.0

func _settings_button(overlay: Control, pos: Vector2, col: Color, text: String, cb: Callable) -> Button:
	var b = Button.new()
	b.text = text
	b.position = pos
	b.size = Vector2(400, 52)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", UIFont.title(2))
	b.add_theme_font_size_override("font_size", 15)
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(col.r * 0.18, col.g * 0.18, col.b * 0.24, 1)
	sb.border_color = Color(col.r, col.g, col.b, 0.8)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_disabled_color"]:
		b.add_theme_color_override(st, col.lightened(0.2))
	if cb.is_valid():
		b.pressed.connect(cb)
	overlay.add_child(b)
	return b

func _show_level_select(ui: CanvasLayer):
	var max_lvl = _load_max_level()
	var all_stars = _load_all_stars()
	var overlay = ColorRect.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.color = Color(0.0, 0.0, 0.0, 0.93)
	ui.add_child(overlay)

	var title = Label.new()
	# Uzun ekranda liste aşağı uzar, CLOSE her zaman en altta kalır
	var vh = ScreenUtil.viewport_height(self)
	var top = ScreenUtil.safe_top(self)

	title.text = "🗺️ SELECT LEVEL"
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position.y = 14 + top
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(0.3, 1.0, 0.5))
	title.add_theme_color_override("font_shadow_color", Color(0.0, 0.3, 0.1, 0.8))
	title.add_theme_constant_override("shadow_outline_size", 6)
	overlay.add_child(title)

	var sub = Label.new()
	sub.text = Lang.t("Reached: Level %d / 50") % max_lvl
	sub.set_anchors_preset(Control.PRESET_TOP_WIDE)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.position.y = 46 + top
	sub.add_theme_font_size_override("font_size", 14)
	sub.add_theme_color_override("font_color", Color(0.5, 0.8, 0.6, 0.8))
	overlay.add_child(sub)

	var level_emojis = ["🔰","⚡","🔥","💎","🌊","🌙","🎯","🚀","👾","🏆",
						"💥","🎮","🌀","☄️","🔮","💀","🌟","⚔️","🧨","🎖️",
						"🔵","🟣","🔴","🟢","🟡","🌑","🌒","🌓","🌔","🌕",
						"🧊","🌋","🌪️","⚗️","🔬","🧬","🛸","🌈","🎆","💫",
						"🦾","🤖","👁️","🧿","🎯","⚡","🔱","🏴","☠️","🎖️"]

	var btn_w = 86.0
	var btn_h = 72.0
	var cols = 5
	var gap_x = 8.0
	var gap_y = 6.0
	var total_w = cols * btn_w + (cols - 1) * gap_x
	var start_x = (480 - total_w) / 2

	var scroll = ScrollContainer.new()
	scroll.size = Vector2(480, vh - 68 - top - 60)
	scroll.position = Vector2(0, 68 + top)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	overlay.add_child(scroll)

	var content = Control.new()
	var rows = int(ceil(50.0 / cols))
	content.custom_minimum_size = Vector2(480, rows * (btn_h + gap_y) + 10)
	scroll.add_child(content)

	for i in 50:
		var col = i % cols
		var row = i / cols
		var bx = start_x + col * (btn_w + gap_x)
		var by = row * (btn_h + gap_y) + 4
		var lvl = i + 1
		var is_unlocked = lvl <= max_lvl
		var lvl_stars = all_stars[i] if is_unlocked else 0

		var bbg = ColorRect.new()
		bbg.size = Vector2(btn_w, btn_h)
		bbg.position = Vector2(bx, by)
		bbg.color = Color(0.0, 0.15, 0.08, 1.0) if is_unlocked else Color(0.06, 0.06, 0.1, 1.0)
		content.add_child(bbg)

		var btop = ColorRect.new()
		btop.size = Vector2(btn_w, 3)
		btop.position = Vector2(bx, by)
		btop.color = Color(0.3, 1.0, 0.4, 0.8) if is_unlocked else Color(0.2, 0.2, 0.25, 0.5)
		content.add_child(btop)

		var emoji_lbl = Label.new()
		emoji_lbl.text = level_emojis[i] if i < level_emojis.size() else "🎮"
		emoji_lbl.position = Vector2(bx + btn_w/2 - 12, by + 4)
		emoji_lbl.add_theme_font_size_override("font_size", 18)
		if not is_unlocked:
			emoji_lbl.modulate = Color(1, 1, 1, 0.25)
		content.add_child(emoji_lbl)

		var num_lbl = Label.new()
		num_lbl.text = str(lvl) if is_unlocked else "🔒"
		num_lbl.size = Vector2(btn_w, 18)
		num_lbl.position = Vector2(bx, by + 26)
		num_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num_lbl.add_theme_font_size_override("font_size", 12)
		num_lbl.add_theme_color_override("font_color",
			Color(0.3, 1.0, 0.5) if is_unlocked else Color(0.3, 0.3, 0.4, 0.5))
		content.add_child(num_lbl)

		var star_text = ""
		for s in 3:
			star_text += "⭐" if s < lvl_stars else "☆"
		var star_lbl = Label.new()
		star_lbl.text = star_text
		star_lbl.size = Vector2(btn_w, 18)
		star_lbl.position = Vector2(bx, by + btn_h - 20)
		star_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		star_lbl.add_theme_font_size_override("font_size", 10)
		if lvl_stars == 0:
			star_lbl.modulate = Color(1, 1, 1, 0.3)
		content.add_child(star_lbl)

		var bbtn = Button.new()
		bbtn.size = Vector2(btn_w, btn_h)
		bbtn.position = Vector2(bx, by)
		bbtn.flat = true
		bbtn.text = ""
		if is_unlocked:
			var level_num = lvl
			bbtn.pressed.connect(func():
				overlay.queue_free()
				LevelTransition.flash_and_load("res://scenes/Level%d.tscn" % level_num)
			)
		content.add_child(bbtn)

	# CLOSE butonu scroll dışında sabit altta
	var close_bg = ColorRect.new()
	close_bg.size = Vector2(200, 50)
	close_bg.position = Vector2(140, vh - 54)
	close_bg.color = Color(0.05, 0.15, 0.05, 1.0)
	overlay.add_child(close_bg)
	var close_line2 = ColorRect.new()
	close_line2.size = Vector2(200, 3)
	close_line2.position = Vector2(140, vh - 54)
	close_line2.color = Color(0.3, 1.0, 0.4, 0.8)
	overlay.add_child(close_line2)
	var close_btn = Button.new()
	close_btn.text = "✕  CLOSE"
	close_btn.size = Vector2(200, 50)
	close_btn.position = Vector2(140, vh - 54)
	close_btn.flat = true
	close_btn.add_theme_font_size_override("font_size", 18)
	close_btn.add_theme_color_override("font_color", Color(0.3, 1.0, 0.5))
	close_btn.pressed.connect(func(): overlay.queue_free())
	overlay.add_child(close_btn)

# Üst çubuk butonu: buton + ikon + etiket. Dönen: kaydırma için düğümler
func _top_button(ui: CanvasLayer, pos: Vector2, w: float, icon: String, accent: Color, text: String, cb: Callable) -> Array:
	var panel = Node2D.new()
	panel.set_script(_get_hud_button_script(icon, accent, w))
	panel.position = pos
	ui.add_child(panel)
	var lbl = Label.new()
	lbl.text = text
	lbl.size = Vector2(w, 18)
	lbl.position = pos + Vector2(0, 34)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", UIFont.title(1))
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", accent.lightened(0.15))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(lbl)
	var btn = Button.new()
	btn.size = Vector2(w, 56)
	btn.position = pos
	btn.flat = true
	btn.text = ""
	btn.focus_mode = Control.FOCUS_NONE
	btn.pressed.connect(cb)
	ui.add_child(btn)
	return [panel, lbl, btn]

func _get_hud_button_script(icon_type: String, accent: Color, width: float = 90.0) -> GDScript:
	var s = GDScript.new()
	var r = accent.r
	var g = accent.g
	var b = accent.b
	var icon = icon_type
	s.source_code = """
extends Node2D
var time: float = 0.0
func _process(delta):
	time += delta
	queue_redraw()
func _draw():
	var accent = Color(%f, %f, %f, 1.0)
	var icon_type = "%s"
	var pulse = 0.6 + sin(time * 2.2) * 0.25
	var w = %f
	var h = 56.0
	draw_rect(Rect2(0, 0, w, h), Color(0.04, 0.05, 0.1, 0.92))
	draw_rect(Rect2(0, 0, w, h), Color(accent.r, accent.g, accent.b, 0.06))
	for cx in [3.0, w - 3.0]:
		for cy in [3.0, h - 3.0]:
			draw_circle(Vector2(cx, cy), 1.6, Color(accent.r, accent.g, accent.b, 0.7))
	draw_rect(Rect2(0, 0, w, 2), Color(accent.r, accent.g, accent.b, 0.5 + pulse * 0.3))
	draw_rect(Rect2(0, h - 2, w, 2), Color(accent.r, accent.g, accent.b, 0.3))
	draw_rect(Rect2(0, 0, 2, h), Color(accent.r, accent.g, accent.b, 0.5 + pulse * 0.3))
	draw_rect(Rect2(w - 2, 0, 2, h), Color(accent.r, accent.g, accent.b, 0.3))
	var icon_c = Vector2(w / 2.0, 17)
	if icon_type == "trophy":
		draw_circle(icon_c + Vector2(0, -2), 8, Color(accent.r, accent.g, accent.b, 0.15 + pulse * 0.1))
		var cup = PackedVector2Array([
			Vector2(icon_c.x - 6, icon_c.y - 6), Vector2(icon_c.x + 6, icon_c.y - 6),
			Vector2(icon_c.x + 4, icon_c.y + 3), Vector2(icon_c.x - 4, icon_c.y + 3),
		])
		draw_colored_polygon(cup, accent)
		draw_arc(icon_c + Vector2(-7, -4), 3, PI * 0.3, PI * 1.7, 8, accent, 1.5)
		draw_arc(icon_c + Vector2(7, -4), 3, -PI * 0.3, -PI * 1.7, 8, accent, 1.5)
		draw_rect(Rect2(icon_c.x - 1.5, icon_c.y + 3, 3, 4), accent)
		draw_rect(Rect2(icon_c.x - 5, icon_c.y + 7, 10, 2), accent)
		draw_circle(icon_c + Vector2(-2, -3), 1.3, Color(1, 1, 1, 0.8))
	elif icon_type == "portal":
		draw_circle(icon_c, 9, Color(accent.r, accent.g, accent.b, 0.12 + pulse * 0.1))
		draw_arc(icon_c, 7, time * 2.0, time * 2.0 + TAU * 0.7, 16, accent, 2.0)
		draw_arc(icon_c, 7, time * 2.0 + PI, time * 2.0 + PI + TAU * 0.7, 16, Color(1, 1, 1, 0.5), 1.2)
		draw_circle(icon_c, 3.5, Color(accent.r, accent.g, accent.b, 0.7 + pulse * 0.3))
		draw_circle(icon_c, 1.6, Color(1, 1, 1, 0.8))
	elif icon_type == "shop":
		# alışveriş çantası
		draw_circle(icon_c, 9, Color(accent.r, accent.g, accent.b, 0.12 + pulse * 0.1))
		draw_arc(icon_c + Vector2(0, -4), 4.5, PI, TAU, 10, accent, 2.0)
		draw_colored_polygon(PackedVector2Array([icon_c + Vector2(-8, -4), icon_c + Vector2(8, -4),
			icon_c + Vector2(9, 9), icon_c + Vector2(-9, 9)]), accent)
		draw_circle(icon_c + Vector2(0, 3), 2.4, Color(1, 1, 1, 0.85))
	elif icon_type == "gear":
		# ayarlar: dişli çark
		draw_circle(icon_c, 10, Color(accent.r, accent.g, accent.b, 0.12 + pulse * 0.1))
		for k in 8:
			var ga = k * TAU / 8.0 + time * 0.4
			var gd = Vector2(cos(ga), sin(ga))
			var go = gd.orthogonal()
			draw_colored_polygon(PackedVector2Array([icon_c + gd * 6.0 + go * 2.2, icon_c + gd * 10.0 + go * 1.6,
				icon_c + gd * 10.0 - go * 1.6, icon_c + gd * 6.0 - go * 2.2]), accent)
		draw_circle(icon_c, 7.0, accent)
		draw_circle(icon_c, 3.0, Color(0.04, 0.05, 0.1, 1.0))
	elif icon_type == "podium":
		# skor tablosu: 1-2-3 kürsüsü
		draw_circle(icon_c, 9, Color(accent.r, accent.g, accent.b, 0.12 + pulse * 0.1))
		draw_rect(Rect2(icon_c.x - 3.5, icon_c.y - 6, 7, 13), accent)
		draw_rect(Rect2(icon_c.x - 11, icon_c.y - 1, 7, 8), Color(accent.r, accent.g, accent.b, 0.75))
		draw_rect(Rect2(icon_c.x + 4, icon_c.y + 2, 7, 5), Color(accent.r, accent.g, accent.b, 0.55))
		draw_circle(icon_c + Vector2(0, -10), 2.2, Color(1, 1, 1, 0.85))
""" % [r, g, b, icon, width]
	s.reload()
	return s

func _get_logo_script() -> GDScript:
	var s = GDScript.new()
	s.source_code = """
extends Node2D
var time: float = 0.0
func _process(delta):
	time += delta
	queue_redraw()
func _rrect(pos, size, radius, color, segments=3):
	var r = clamp(radius, 0.0, min(size.x, size.y) / 2.0)
	var x0 = pos.x
	var y0 = pos.y
	var x1 = pos.x + size.x
	var y1 = pos.y + size.y
	var pts = PackedVector2Array()
	var corners = [
		Vector2(x1 - r, y0 + r),
		Vector2(x1 - r, y1 - r),
		Vector2(x0 + r, y1 - r),
		Vector2(x0 + r, y0 + r),
	]
	var start_angles = [-PI / 2.0, 0.0, PI / 2.0, PI]
	for c in 4:
		var center = corners[c]
		var start_angle = start_angles[c]
		for i in range(segments + 1):
			var angle = start_angle + (PI / 2.0) * float(i) / float(segments)
			pts.append(center + Vector2(cos(angle), sin(angle)) * r)
	draw_colored_polygon(pts, color)
func _build_u_shape(outer_r, arm_w, arm_top, bottom_curve_y, segments=12):
	var inner_r = outer_r - arm_w
	var pts = PackedVector2Array()
	pts.append(Vector2(-outer_r, arm_top))
	pts.append(Vector2(-outer_r, bottom_curve_y))
	for i in range(segments + 1):
		var ang = PI - (PI * i / segments)
		pts.append(Vector2(cos(ang) * outer_r, bottom_curve_y + sin(ang) * outer_r))
	pts.append(Vector2(outer_r, arm_top))
	pts.append(Vector2(inner_r, arm_top))
	pts.append(Vector2(inner_r, bottom_curve_y))
	for i in range(segments + 1):
		var ang2 = (PI * i / segments)
		pts.append(Vector2(cos(ang2) * inner_r, bottom_curve_y + sin(ang2) * inner_r))
	pts.append(Vector2(-inner_r, arm_top))
	pts.append(Vector2(-outer_r, arm_top))
	return pts
func _draw_hologram_ring(center, color, alpha_mult):
	for i in 3:
		var ry = 3.0 - i * 0.5
		var rx = 13.0 - i * 2.0
		var a = (0.5 - i * 0.13) * alpha_mult
		var pts = PackedVector2Array()
		for s in 20:
			var ang = TAU * s / 20.0
			pts.append(center + Vector2(cos(ang) * rx, sin(ang) * ry))
		for s in pts.size():
			draw_line(pts[s], pts[(s + 1) % pts.size()], Color(color.r, color.g, color.b, a), 1.3)
	var cone = PackedVector2Array([
		center + Vector2(-7, 0), center + Vector2(7, 0),
		center + Vector2(2, -22), center + Vector2(-2, -22)
	])
	draw_colored_polygon(cone, Color(color.r, color.g, color.b, 0.18 * alpha_mult))
	draw_line(center + Vector2(0, 0), center + Vector2(0, -22), Color(color.r, color.g, color.b, 0.6 * alpha_mult), 1.5)
func _draw():
	var pulse = 0.5 + sin(time * 1.8) * 0.5
	var idle_breathe = 0.5 + sin(time * 1.8) * 0.5

	var metal = Color(0.42, 0.43, 0.48)
	var metal_dark = Color(0.22, 0.23, 0.27)
	var metal_light = Color(0.62, 0.63, 0.7)
	var carbon = Color(0.12, 0.12, 0.14)
	var red = Color(0.85, 0.15, 0.15)
	var blue = Color(0.15, 0.5, 0.95)
	var core_color = Color(0.4, 0.75, 1.0)
	var core_glow = Color(0.0, 0.7, 1.0)

	draw_circle(Vector2(0, -2), 50, Color(core_glow.r, core_glow.g, core_glow.b, 0.05 + idle_breathe * 0.05))
	draw_circle(Vector2(0, -2), 70, Color(0.0, 0.5, 1.0, 0.08 + pulse * 0.05))

	var outer_r = 17.0
	var arm_w = 9.0
	var arm_top = -28.0
	var bottom_curve_y = 4.0
	var u_body = _build_u_shape(outer_r, arm_w, arm_top, bottom_curve_y, 12)
	draw_colored_polygon(u_body, metal)

	var inner_r = outer_r - arm_w
	var shadow_pts = PackedVector2Array()
	for i in range(13):
		var ang3 = (PI * i / 12.0)
		shadow_pts.append(Vector2(cos(ang3) * inner_r, bottom_curve_y + sin(ang3) * inner_r))
	shadow_pts.append(Vector2(0, bottom_curve_y))
	draw_colored_polygon(shadow_pts, Color(metal_dark.r, metal_dark.g, metal_dark.b, 0.35))

	_rrect(Vector2(-outer_r, arm_top), Vector2(2.5, 24), 1.0, metal_light)
	_rrect(Vector2(outer_r - 2.5, arm_top), Vector2(2.5, 24), 1.0, metal_light)
	_rrect(Vector2(-13.5, arm_top + 5), Vector2(3, 18), 1.5, carbon)
	_rrect(Vector2(11.5, arm_top + 5), Vector2(3, 18), 1.5, carbon)
	draw_arc(Vector2(0, bottom_curve_y), outer_r - 1.0, PI * 1.05, PI * 1.95, 16,
		Color(metal_light.r, metal_light.g, metal_light.b, 0.3), 1.2)

	_rrect(Vector2(-19, arm_top - 9), Vector2(13, 11), 2.0, metal)
	_rrect(Vector2(6, arm_top - 9), Vector2(13, 11), 2.0, metal)
	draw_circle(Vector2(-12.5, arm_top - 4), 4.0, Color(0.05, 0.05, 0.06))
	draw_circle(Vector2(-12.5, arm_top - 4), 3.0, red)
	draw_rect(Rect2(-14.5, arm_top - 4.6, 4, 1.2), Color(1, 0.8, 0.8, 0.9))
	draw_circle(Vector2(12.5, arm_top - 4), 4.0, Color(0.05, 0.05, 0.06))
	draw_circle(Vector2(12.5, arm_top - 4), 3.0, blue)
	draw_rect(Rect2(10.5, arm_top - 6.6, 1.2, 4), Color(0.8, 0.9, 1, 0.9))
	draw_rect(Rect2(8.9, arm_top - 4.6, 4, 1.2), Color(0.8, 0.9, 1, 0.9))

	var holo_alpha = 0.55 + pulse * 0.35
	_draw_hologram_ring(Vector2(-12.5, arm_top - 9), red, holo_alpha)
	_draw_hologram_ring(Vector2(12.5, arm_top - 9), blue, holo_alpha)

	var gem_scale = 0.9 + pulse * 0.15
	var gem_r = 9.0 * gem_scale
	draw_circle(Vector2(0, -10), gem_r + 6, Color(core_glow.r, core_glow.g, core_glow.b, 0.18 + pulse * 0.12))
	var gem_pts = PackedVector2Array([
		Vector2(0, -10 - gem_r), Vector2(gem_r * 0.55, -10),
		Vector2(0, -10 + gem_r), Vector2(-gem_r * 0.55, -10),
	])
	draw_colored_polygon(gem_pts, Color(core_color.r, core_color.g, core_color.b, 0.9))
	draw_line(Vector2(0, -10 - gem_r), Vector2(0, -10 + gem_r), Color(1, 1, 1, 0.4), 0.8)
	draw_line(Vector2(-gem_r * 0.55, -10), Vector2(gem_r * 0.55, -10), Color(1, 1, 1, 0.4), 0.8)
	draw_circle(Vector2(0, -10), gem_r * 0.3, Color(1.0, 1.0, 1.0, 0.5))
	draw_arc(Vector2(0, -10), gem_r + 3, time * 1.3, time * 1.3 + TAU * 0.55, 16,
		Color(core_glow.r, core_glow.g, core_glow.b, 0.45), 1.3)

	for i in 6:
		var angle = -PI*0.35+i*PI*0.14
		var r1 = 56.0
		var r2 = 74.0+i*3
		var fade = (0.5-i*0.07)*pulse*1.4
		if fade > 0:
			draw_line(Vector2(cos(angle)*r1,sin(angle)*r1), Vector2(cos(angle)*r2,sin(angle)*r2), Color(0.0,0.9,1.0,fade), 2.0)
"""
	s.reload()
	return s

func _get_title_decor_script() -> GDScript:
	var s = GDScript.new()
	s.source_code = """
extends Node2D
var time: float = 0.0
var particles: Array = []
func _ready():
	for i in 14:
		particles.append({
			"angle": randf() * TAU,
			"radius": randf_range(140, 200),
			"speed": randf_range(0.08, 0.22) * (1 if randi() % 2 == 0 else -1),
			"size": randf_range(1.0, 2.4),
			"phase": randf() * TAU,
		})
func _process(delta):
	time += delta
	queue_redraw()
func _draw():
	var pulse = 0.5 + sin(time * 1.5) * 0.5
	draw_arc(Vector2(0, 0), 185, time * 0.12, time * 0.12 + TAU * 0.4, 40, Color(0.0, 0.7, 1.0, 0.12 + pulse * 0.06), 1.5)
	draw_arc(Vector2(0, 0), 185, time * 0.12 + PI, time * 0.12 + PI + TAU * 0.4, 40, Color(0.7, 0.3, 1.0, 0.1 + pulse * 0.05), 1.5)
	draw_arc(Vector2(0, 0), 150, -time * 0.18, -time * 0.18 + TAU * 0.25, 30, Color(0.0, 0.9, 1.0, 0.1), 1.0)
	for p in particles:
		var ang = p["angle"] + time * p["speed"]
		var r = p["radius"]
		var pos = Vector2(cos(ang) * r, sin(ang) * r * 0.4)
		var tw = 0.4 + sin(time * 2.0 + p["phase"]) * 0.3
		draw_circle(pos, p["size"], Color(0.4, 0.85, 1.0, tw * 0.5))
"""
	s.reload()
	return s

func _get_bg_script() -> GDScript:
	var s = GDScript.new()
	s.source_code = """
extends Node2D
var time: float = 0.0
var pts: Array = []
func _h() -> float:
	return get_viewport_rect().size.y
func _ready():
	for i in 50:
		pts.append({"pos":Vector2(randf()*480,randf()*_h()),"vel":Vector2(randf_range(-15,15),randf_range(-35,-8)),"life":randf()*6.0,"max_life":randf_range(4.0,9.0),"size":randf_range(1.5,3.5),"hue":randf_range(0.55,0.72)})
func _process(delta):
	time += delta
	for p in pts:
		p.life += delta
		p.pos += p.vel * delta
		if p.life >= p.max_life or p.pos.y < -5:
			p.pos = Vector2(randf()*480, _h() + 6)
			p.vel = Vector2(randf_range(-15,15),randf_range(-35,-8))
			p.life = 0.0
			p.max_life = randf_range(4.0,9.0)
	queue_redraw()
func _draw():
	var h = _h()
	draw_rect(Rect2(0,0,480,h), Color(0.03,0.02,0.12))
	for i in 8:
		draw_line(Vector2(i*68,0),Vector2(i*68,h),Color(0.0,0.4,1.0,0.04))
	for i in int(h / 68.0) + 1:
		draw_line(Vector2(0,i*68),Vector2(480,i*68),Color(0.0,0.4,1.0,0.04))
	for p in pts:
		var a = sin(p.life/p.max_life*PI)*0.7
		draw_circle(p.pos, p.size, Color.from_hsv(p.hue,0.8,1.0,a))
"""
	s.reload()
	return s

func _get_hero_preview_script(hero_id: int) -> GDScript:
	var s = GDScript.new()
	var hid = hero_id
	s.source_code = """
extends Node2D
var time: float = 0.0
func _process(delta):
	time += delta
	queue_redraw()
func _rrect(pos, size, radius, color, segments=3):
	var r = clamp(radius, 0.0, min(size.x, size.y) / 2.0)
	var x0 = pos.x
	var y0 = pos.y
	var x1 = pos.x + size.x
	var y1 = pos.y + size.y
	var pts = PackedVector2Array()
	var corners = [
		Vector2(x1 - r, y0 + r),
		Vector2(x1 - r, y1 - r),
		Vector2(x0 + r, y1 - r),
		Vector2(x0 + r, y0 + r),
	]
	var start_angles = [-PI / 2.0, 0.0, PI / 2.0, PI]
	for c in 4:
		var center = corners[c]
		var start_angle = start_angles[c]
		for i in range(segments + 1):
			var angle = start_angle + (PI / 2.0) * float(i) / float(segments)
			pts.append(center + Vector2(cos(angle), sin(angle)) * r)
	draw_colored_polygon(pts, color)
func _draw():
	var hid = %d
	if hid == 0:
		var armor = Color(0.52, 0.54, 0.7)
		var armor_dark = Color(0.3, 0.31, 0.44)
		var armor_light = Color(0.72, 0.74, 0.9)
		var visor_dark = Color(0.0, 0.0, 0.08, 0.95)
		var cyan = Color(0.0, 0.83, 1.0)
		_rrect(Vector2(-9, 8), Vector2(6, 12), 2.0, armor_dark)
		_rrect(Vector2(3, 8), Vector2(6, 12), 2.0, armor_dark)
		_rrect(Vector2(-11, 17), Vector2(9, 7), 2.5, armor)
		_rrect(Vector2(2, 17), Vector2(9, 7), 2.5, armor)
		var torso_pts = PackedVector2Array([
			Vector2(-13, -9), Vector2(13, -9),
			Vector2(11, 3), Vector2(8, 11),
			Vector2(-8, 11), Vector2(-11, 3),
		])
		draw_colored_polygon(torso_pts, armor)
		_rrect(Vector2(-13, -9), Vector2(26, 4), 2.0, armor_light)
		draw_circle(Vector2(-8, -5), 1.7, Color(0.15, 0.4, 0.85))
		draw_circle(Vector2(8, -5), 1.7, Color(0.85, 0.2, 0.2))
		_rrect(Vector2(-6, -2), Vector2(12, 2), 1.0, Color(cyan.r, cyan.g, cyan.b, 0.25))
		draw_circle(Vector2(0, 2), 5, Color(cyan.r, cyan.g, cyan.b, 0.7))
		draw_circle(Vector2(0, 2), 3, Color(1.0, 1.0, 1.0, 0.6))
		draw_circle(Vector2(-14, -7), 6.0, armor_dark)
		draw_circle(Vector2(-14, -8), 4.2, armor)
		draw_circle(Vector2(14, -7), 6.0, armor_dark)
		draw_circle(Vector2(14, -8), 4.2, armor)
		_rrect(Vector2(-19, -6), Vector2(7, 14), 3.0, armor)
		_rrect(Vector2(12, -6), Vector2(7, 14), 3.0, armor)
		draw_circle(Vector2(-15.5, 10), 4.2, armor_dark)
		draw_circle(Vector2(15.5, 10), 4.2, armor_dark)
		draw_circle(Vector2(-15.5, 10), 2.0, Color(cyan.r, cyan.g, cyan.b, 0.5))
		draw_circle(Vector2(15.5, 10), 2.0, Color(cyan.r, cyan.g, cyan.b, 0.5))
		_rrect(Vector2(-10, -25), Vector2(20, 17), 5.0, armor_dark)
		_rrect(Vector2(-10, -25), Vector2(20, 5), 4.0, armor_light)
		_rrect(Vector2(-12, -19), Vector2(2, 8), 1.0, armor)
		_rrect(Vector2(10, -19), Vector2(2, 8), 1.0, armor)
		_rrect(Vector2(-1, -32), Vector2(2, 8), 1.0, armor)
		var ant_size0 = 4 + sin(time * 3) * 0.8
		draw_circle(Vector2(0, -33), ant_size0, Color(cyan.r, cyan.g, cyan.b, 0.9))
		draw_circle(Vector2(0, -33), ant_size0 * 0.5, Color(1, 1, 1, 0.9))
		_rrect(Vector2(-8, -21), Vector2(16, 8), 3.0, visor_dark)
		draw_circle(Vector2(-4, -17), 3.2, Color(cyan.r, cyan.g, cyan.b, 0.9))
		draw_circle(Vector2(-4, -17), 1.8, Color(1, 1, 1, 0.85))
		draw_circle(Vector2(4, -17), 3.2, Color(cyan.r, cyan.g, cyan.b, 0.9))
		draw_circle(Vector2(4, -17), 1.8, Color(1, 1, 1, 0.85))
	elif hid == 1:
		var pink = Color(1.0, 0.4, 0.7)
		var light_pink = Color(1.0, 0.75, 0.88)
		var white = Color(0.97, 0.96, 1.0)
		var dark_pink = Color(0.85, 0.25, 0.55)
		_rrect(Vector2(-9, 8), Vector2(6, 12), 2.0, Color(0.9, 0.55, 0.75))
		_rrect(Vector2(3, 8), Vector2(6, 12), 2.0, Color(0.9, 0.55, 0.75))
		_rrect(Vector2(-11, 17), Vector2(9, 7), 3.0, light_pink)
		_rrect(Vector2(2, 17), Vector2(9, 7), 3.0, light_pink)
		var torso_pts1 = PackedVector2Array([
			Vector2(-13, -9), Vector2(13, -9),
			Vector2(11, 3), Vector2(8, 11),
			Vector2(-8, 11), Vector2(-11, 3),
		])
		draw_colored_polygon(torso_pts1, white)
		_rrect(Vector2(-13, -9), Vector2(26, 4), 2.0, Color(1.0, 0.7, 0.85, 0.85))
		draw_circle(Vector2(-3, -1), 4, pink)
		draw_circle(Vector2(3, -1), 4, pink)
		draw_circle(Vector2(0, 2), 4.5, pink)
		draw_circle(Vector2(0, 0), 3, Color(1, 1, 1, 0.7))
		draw_circle(Vector2(-14, -7), 6.0, light_pink)
		draw_circle(Vector2(-14, -8), 4.2, white)
		draw_circle(Vector2(14, -7), 6.0, light_pink)
		draw_circle(Vector2(14, -8), 4.2, white)
		_rrect(Vector2(-19, -6), Vector2(7, 14), 3.0, Color(0.9, 0.65, 0.8))
		_rrect(Vector2(12, -6), Vector2(7, 14), 3.0, Color(0.9, 0.65, 0.8))
		draw_circle(Vector2(-15.5, 10), 4.2, light_pink)
		draw_circle(Vector2(15.5, 10), 4.2, light_pink)
		draw_circle(Vector2(-15.5, 10), 2.0, Color(pink.r, pink.g, pink.b, 0.6))
		draw_circle(Vector2(15.5, 10), 2.0, Color(pink.r, pink.g, pink.b, 0.6))
		_rrect(Vector2(-10, -25), Vector2(20, 17), 5.0, white)
		_rrect(Vector2(-10, -25), Vector2(20, 5), 4.0, Color(1.0, 0.6, 0.8, 0.85))
		_rrect(Vector2(-12, -19), Vector2(2, 8), 1.0, light_pink)
		_rrect(Vector2(10, -19), Vector2(2, 8), 1.0, light_pink)
		_rrect(Vector2(-1, -32), Vector2(2, 8), 1.0, light_pink)
		var pts_bow1 = PackedVector2Array([Vector2(-7,-30), Vector2(-1,-34), Vector2(-1,-28)])
		draw_colored_polygon(pts_bow1, dark_pink)
		var pts_bow2 = PackedVector2Array([Vector2(7,-30), Vector2(1,-34), Vector2(1,-28)])
		draw_colored_polygon(pts_bow2, dark_pink)
		draw_circle(Vector2(0, -31), 2.5, Color(1.0, 0.5, 0.75))
		var ant_size1 = 4 + sin(time * 3) * 0.8
		draw_circle(Vector2(0, -33), ant_size1, Color(1.0, 0.4, 0.7, 0.9))
		draw_circle(Vector2(0, -33), ant_size1 * 0.5, Color(1, 1, 1, 0.9))
		_rrect(Vector2(-8, -21), Vector2(16, 8), 3.0, Color(0.1, 0.0, 0.05, 0.85))
		draw_circle(Vector2(-4, -17), 3.2, Color(1.0, 0.3, 0.6, 0.9))
		draw_circle(Vector2(-4, -17), 1.8, Color(1, 1, 1, 0.85))
		draw_circle(Vector2(4, -17), 3.2, Color(1.0, 0.3, 0.6, 0.9))
		draw_circle(Vector2(4, -17), 1.8, Color(1, 1, 1, 0.85))
	elif hid == 2:
		var dark = Color(0.1, 0.07, 0.16)
		var darker = Color(0.06, 0.04, 0.1)
		_rrect(Vector2(-9, 8), Vector2(6, 12), 2.0, darker)
		_rrect(Vector2(3, 8), Vector2(6, 12), 2.0, darker)
		_rrect(Vector2(-11, 17), Vector2(9, 7), 2.5, dark)
		_rrect(Vector2(2, 17), Vector2(9, 7), 2.5, dark)
		var torso_pts2 = PackedVector2Array([
			Vector2(-13, -9), Vector2(13, -9),
			Vector2(11, 3), Vector2(8, 11),
			Vector2(-8, 11), Vector2(-11, 3),
		])
		draw_colored_polygon(torso_pts2, dark)
		_rrect(Vector2(-13, -9), Vector2(26, 4), 2.0, Color(0.7, 0.0, 0.9, 0.85))
		draw_circle(Vector2(0, 1), 6, Color(0.5, 0.0, 0.8, 0.7))
		draw_circle(Vector2(0, 1), 4, Color(0.8, 0.0, 0.1, 0.9))
		draw_circle(Vector2(0, 1), 2.5, Color(1.0, 0.3, 0.0, 0.9))
		draw_circle(Vector2(-14, -7), 6.0, darker)
		draw_circle(Vector2(-14, -8), 4.2, dark)
		draw_circle(Vector2(14, -7), 6.0, darker)
		draw_circle(Vector2(14, -8), 4.2, dark)
		_rrect(Vector2(-19, -6), Vector2(7, 14), 3.0, dark)
		_rrect(Vector2(12, -6), Vector2(7, 14), 3.0, dark)
		draw_circle(Vector2(-15.5, 10), 4.2, darker)
		draw_circle(Vector2(15.5, 10), 4.2, darker)
		for i in 3:
			draw_line(Vector2(-18 + i*3, 9), Vector2(-19 + i*3, 15), Color(0.5, 0.0, 0.8, 0.7), 1.5)
			draw_line(Vector2(12 + i*3, 9), Vector2(13 + i*3, 15), Color(0.5, 0.0, 0.8, 0.7), 1.5)
		_rrect(Vector2(-10, -25), Vector2(20, 17), 5.0, dark)
		_rrect(Vector2(-10, -25), Vector2(20, 5), 4.0, Color(0.75, 0.0, 0.85, 0.85))
		_rrect(Vector2(-12, -19), Vector2(2, 8), 1.0, dark)
		_rrect(Vector2(10, -19), Vector2(2, 8), 1.0, dark)
		var horn1 = PackedVector2Array([Vector2(-7,-25), Vector2(-3,-25), Vector2(-6,-33)])
		draw_colored_polygon(horn1, Color(0.5, 0.0, 0.8, 0.85))
		var horn2 = PackedVector2Array([Vector2(7,-25), Vector2(3,-25), Vector2(6,-33)])
		draw_colored_polygon(horn2, Color(0.5, 0.0, 0.8, 0.85))
		_rrect(Vector2(-1, -32), Vector2(2, 8), 1.0, Color(0.15, 0.1, 0.2))
		var ant_size2 = 4.5 + sin(time * 4) * 1.0
		draw_circle(Vector2(0, -33), ant_size2, Color(0.7, 0.0, 1.0, 0.9))
		draw_circle(Vector2(0, -33), ant_size2 * 0.45, Color(1.0, 0.5, 0.0, 0.9))
		_rrect(Vector2(-8, -21), Vector2(16, 8), 3.0, Color(0.05, 0.0, 0.08, 0.95))
		draw_circle(Vector2(-4, -17), 3.6, Color(0.9, 0.0, 0.0, 0.9))
		draw_circle(Vector2(-4, -17), 2.2, Color(1.0, 0.4, 0.0, 0.9))
		draw_circle(Vector2(4, -17), 3.6, Color(0.9, 0.0, 0.0, 0.9))
		draw_circle(Vector2(4, -17), 2.2, Color(1.0, 0.4, 0.0, 0.9))
	elif hid == 3:
		var gold = Color(0.85, 0.65, 0.0)
		var light_gold = Color(1.0, 0.88, 0.3)
		var green = Color(0.22, 0.4, 0.16)
		var dark_green = Color(0.12, 0.24, 0.08)
		_rrect(Vector2(-10, 8), Vector2(8, 12), 2.0, dark_green)
		_rrect(Vector2(2, 8), Vector2(8, 12), 2.0, dark_green)
		_rrect(Vector2(-12, 17), Vector2(10, 8), 3.0, green)
		_rrect(Vector2(2, 17), Vector2(10, 8), 3.0, green)
		_rrect(Vector2(-12, 17), Vector2(10, 2.5), 1.5, gold)
		_rrect(Vector2(2, 17), Vector2(10, 2.5), 1.5, gold)
		var torso_pts3 = PackedVector2Array([
			Vector2(-15, -10), Vector2(15, -10),
			Vector2(12, 4), Vector2(9, 12),
			Vector2(-9, 12), Vector2(-12, 4),
		])
		draw_colored_polygon(torso_pts3, green)
		_rrect(Vector2(-15, -10), Vector2(30, 4), 1.5, gold)
		draw_circle(Vector2(0, 2), 7, Color(0.2, 0.6, 0.0, 0.7))
		draw_circle(Vector2(0, 2), 5, Color(0.5, 1.0, 0.1, 0.9))
		draw_circle(Vector2(0, 2), 3, Color(1.0, 1.0, 0.5, 1.0))
		draw_arc(Vector2(0, 2), 8.5, 0, TAU, 16, gold, 2.0)
		draw_circle(Vector2(-15, -8), 7.0, dark_green)
		draw_circle(Vector2(-15, -9), 5.0, green)
		draw_circle(Vector2(-15, -9), 2.0, gold)
		draw_circle(Vector2(15, -8), 7.0, dark_green)
		draw_circle(Vector2(15, -9), 5.0, green)
		draw_circle(Vector2(15, -9), 2.0, gold)
		_rrect(Vector2(-23, -7), Vector2(9, 16), 3.0, green)
		_rrect(Vector2(14, -7), Vector2(9, 16), 3.0, green)
		draw_circle(Vector2(-18.5, 11), 5.0, dark_green)
		draw_circle(Vector2(18.5, 11), 5.0, dark_green)
		draw_circle(Vector2(-18.5, 11), 2.6, gold)
		draw_circle(Vector2(18.5, 11), 2.6, gold)
		_rrect(Vector2(-11, -27), Vector2(22, 19), 4.0, dark_green)
		_rrect(Vector2(-11, -27), Vector2(22, 6), 3.0, green)
		_rrect(Vector2(-11, -27), Vector2(22, 2), 1.5, light_gold)
		_rrect(Vector2(-1.5, -35), Vector2(3, 9), 1.5, green)
		var ant_size3 = 4.5 + sin(time * 2.5) * 1.0
		draw_circle(Vector2(0, -36), ant_size3, Color(0.4, 1.0, 0.0, 0.95))
		draw_circle(Vector2(0, -36), ant_size3 * 0.5, Color(1.0, 1.0, 0.5, 0.95))
		_rrect(Vector2(-9, -23), Vector2(18, 9), 3.0, Color(0.0, 0.05, 0.0, 0.95))
		_rrect(Vector2(-7, -20), Vector2(14, 4), 2.0, Color(0.3, 1.0, 0.1, 0.5))
		draw_circle(Vector2(-4.5, -18), 3.6, Color(0.2, 1.0, 0.0, 0.9))
		draw_circle(Vector2(-4.5, -18), 2.0, Color(0.8, 1.0, 0.3, 0.9))
		draw_circle(Vector2(4.5, -18), 3.6, Color(0.2, 1.0, 0.0, 0.9))
		draw_circle(Vector2(4.5, -18), 2.0, Color(0.8, 1.0, 0.3, 0.9))
""" % hid
	s.reload()
	return s

func _on_play():
	LevelTransition.flash_and_load("res://scenes/Level1.tscn")

# ═══ 1.3: Cüzdan, günlük ödül, modlar, mağaza ═══════════════════════════════

func _pill(ui: CanvasLayer, pos: Vector2, w: float, accent: Color) -> Array:
	var bg = Panel.new()
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.05, 0.12, 0.92)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.75)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(15)
	bg.add_theme_stylebox_override("panel", sb)
	bg.position = pos
	bg.size = Vector2(w, 32)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(bg)
	var lbl = Label.new()
	lbl.position = pos
	lbl.size = Vector2(w, 32)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", UIFont.title(1))
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", accent.lightened(0.2))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(lbl)
	var btn = Button.new()
	btn.position = pos
	btn.size = Vector2(w, 32)
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	ui.add_child(btn)
	return [bg, lbl, btn]

func _build_wallet_pill(ui: CanvasLayer) -> Array:
	var p = _pill(ui, Vector2(346, 78), 120, Color(1.0, 0.8, 0.25))
	_wallet_lbl = p[1]
	_wallet_lbl.text = "💰 %d" % Progress.wallet()
	# Metoda bağlı: menü kapanınca Godot bağlantıyı kendisi koparır
	Progress.wallet_changed.connect(_on_wallet_changed)
	p[2].pressed.connect(func(): _show_shop(ui))
	return p

var _wallet_lbl: Label = null

func _on_wallet_changed(v: int) -> void:
	if not is_instance_valid(_wallet_lbl):
		return
	_wallet_lbl.text = "💰 %d" % v
	_wallet_lbl.pivot_offset = Vector2(60, 16)
	var tw = _wallet_lbl.create_tween()
	tw.tween_property(_wallet_lbl, "scale", Vector2(1.2, 1.2), 0.1)
	tw.tween_property(_wallet_lbl, "scale", Vector2.ONE, 0.15)

func _build_gift_pill(ui: CanvasLayer) -> Array:
	var st = Progress.daily_reward_state()
	var p = _pill(ui, Vector2(14, 78), 120, Color(0.4, 1.0, 0.55) if st["available"] else Color(0.5, 0.55, 0.75))
	var lbl: Label = p[1]
	lbl.text = Lang.t("🎁 DAY %d") % st["day"] if st["available"] else "🎁 ✓"
	if st["available"]:
		var tw = p[0].create_tween().set_loops()
		tw.tween_property(p[0], "modulate", Color(1.3, 1.3, 1.3), 0.5)
		tw.tween_property(p[0], "modulate", Color(1, 1, 1), 0.5)
	p[2].pressed.connect(func(): _show_daily_reward(ui))
	return p

func _menu_toast(text: String) -> void:
	Progress.toast("ℹ️", "", text)

func _mode_button(ui: CanvasLayer, pos: Vector2, w: float, accent: Color, text: String, sub: String, locked: bool, cb: Callable) -> void:
	var bg = ColorRect.new()
	bg.size = Vector2(w, 44)
	bg.position = pos
	bg.color = Color(accent.r * 0.12, accent.g * 0.12, accent.b * 0.18, 1.0) if not locked else Color(0.06, 0.06, 0.09, 1.0)
	ui.add_child(bg)
	var line = ColorRect.new()
	line.size = Vector2(w, 2)
	line.position = pos + Vector2(0, 42)
	line.color = Color(accent.r, accent.g, accent.b, 0.9 if not locked else 0.25)
	ui.add_child(line)
	var btn = Button.new()
	btn.text = text
	btn.size = Vector2(w, 44)
	btn.position = pos + Vector2(0, -6 if sub != "" else 0)
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_override("font", UIFont.title(2))
	btn.add_theme_font_size_override("font_size", 15)
	btn.add_theme_color_override("font_color", accent if not locked else Color(0.45, 0.45, 0.55))
	btn.pressed.connect(cb)
	ui.add_child(btn)
	if sub != "":
		var s = Label.new()
		s.text = sub
		s.position = pos + Vector2(0, 25)
		s.size = Vector2(w, 16)
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		s.add_theme_font_size_override("font_size", 10)
		s.add_theme_color_override("font_color", Color(accent.r, accent.g, accent.b, 0.75) if not locked else Color(0.45, 0.45, 0.55))
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ui.add_child(s)

func _build_mode_buttons(ui: CanvasLayer, y: float, max_lvl: int) -> void:
	var unlocked = max_lvl >= 5
	var best = int(Progress.data["endless_best"])
	_mode_button(ui, Vector2(90, y), 146, Color(0.75, 0.5, 1.0), "♾️ ENDLESS",
		(Lang.t("BEST: STAGE %d") % best if best > 0 else "NEW MAGNETS!") if unlocked else "REACH LVL 5", not unlocked,
		func():
			if unlocked:
				RunMode.start_endless()
			else:
				_menu_toast("Reach Level 5 to unlock Endless"))
	var dc = Progress.daily_challenge_state()
	var dsub = Lang.t("TODAY: %s") % Progress.format_time(dc["best_ms"]) if dc["best_ms"] > 0 else Lang.t("+%d 💰 TODAY") % Progress.DAILY_CHALLENGE_REWARD
	_mode_button(ui, Vector2(244, y), 146, Color(1.0, 0.7, 0.25), "📅 DAILY",
		dsub if unlocked else "REACH LVL 5", not unlocked,
		func():
			if unlocked:
				RunMode.start_daily()
			else:
				_menu_toast("Reach Level 5 to unlock the Daily Challenge"))

# ── ARCADE: ana sayfada iki büyük buton (tek dokunuşla oyuna) ───────────────
# Hak: iki oyun ortak, günde 2 ücretsiz; sonra 1 reklam = 3 oyun (ArcadeKit / Progress.arcade_*).
func _arcade_button(ui: CanvasLayer, mode: String, pos: Vector2, sz: Vector2) -> void:
	var col: Color = ArcadeKit.COLORS[mode]
	var ok = ArcadeKit.unlocked()
	var bg = ColorRect.new()
	bg.position = pos
	bg.size = sz
	bg.color = Color(col.r * 0.14, col.g * 0.12, col.b * 0.2, 1.0) if ok else Color(0.06, 0.06, 0.09, 1.0)
	ui.add_child(bg)
	var line = ColorRect.new()
	line.position = pos + Vector2(0, sz.y - 3)
	line.size = Vector2(sz.x, 3)
	line.color = Color(col.r, col.g, col.b, 1.0 if ok else 0.3)
	ui.add_child(line)
	var side = ColorRect.new()
	side.position = pos
	side.size = Vector2(3, sz.y)
	side.color = Color(col.r, col.g, col.b, 0.9 if ok else 0.25)
	ui.add_child(side)
	# canlı küçük önizleme (solda)
	var pv = Node2D.new()
	pv.set_script(load("res://scripts/arcade/ArcadePreview.gd"))
	pv.mode = mode
	var ps = (sz.y - 18.0) / 120.0
	pv.scale = Vector2(ps, ps)
	pv.position = pos + Vector2(8 + 60 * ps, sz.y * 0.5)
	if not ok:
		pv.modulate = Color(0.5, 0.5, 0.55, 0.6)
	ui.add_child(pv)
	var tx = pos.x + 10 + 120 * ps
	var tw = pos.x + sz.x - tx - 4
	var words = ArcadeKit.TITLES[mode].split(" ")
	var t1 = Label.new()
	t1.text = words[0]
	t1.position = Vector2(tx, pos.y + sz.y * 0.5 - 27)
	t1.size = Vector2(tw, 18)
	t1.add_theme_font_override("font", UIFont.title(1))
	t1.add_theme_font_size_override("font_size", 12)
	t1.add_theme_color_override("font_color", Color(col.r, col.g, col.b, 0.85) if ok else Color(0.45, 0.45, 0.55))
	t1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(t1)
	var t2 = Label.new()
	t2.text = words[1]
	t2.position = Vector2(tx, pos.y + sz.y * 0.5 - 13)
	t2.size = Vector2(tw, 22)
	t2.add_theme_font_override("font", UIFont.title(0))
	t2.add_theme_font_size_override("font_size", 15)
	t2.clip_text = true
	t2.add_theme_color_override("font_color", col.lightened(0.3) if ok else Color(0.5, 0.5, 0.6))
	t2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(t2)
	var sub = Label.new()
	sub.position = Vector2(tx, pos.y + sz.y * 0.5 + 10)
	sub.size = Vector2(tw, 14)
	sub.add_theme_font_override("font", UIFont.title(1))
	sub.add_theme_font_size_override("font_size", 9)
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not ok:
		sub.text = "CLEAR LVL 1"
		sub.add_theme_color_override("font_color", Color(0.45, 0.45, 0.55))
	else:
		var free = Progress.arcade_free_left()
		var cr = Progress.arcade_credits()
		sub.text = (Lang.t("▶ %d FREE") % free) if free > 0 else ((Lang.t("▶ %d LEFT") % cr) if cr > 0 else Lang.t("🎬 +%d PLAYS") % Progress.ARCADE_AD_PLAYS)
		sub.add_theme_color_override("font_color", Color(0.85, 0.95, 0.75) if free + cr > 0 else Color(1.0, 0.85, 0.4))
	ui.add_child(sub)
	if ok and not bool(Progress.data.get("arcade_seen", false)):
		var badge = Label.new()
		badge.text = "NEW"
		badge.position = pos + Vector2(sz.x - 34, -8)
		badge.add_theme_font_override("font", UIFont.title(1))
		badge.add_theme_font_size_override("font_size", 10)
		badge.add_theme_color_override("font_color", Color(0.05, 0.05, 0.1))
		var sb = StyleBoxFlat.new()
		sb.bg_color = Color(1.0, 0.85, 0.2)
		sb.set_corner_radius_all(4)
		sb.content_margin_left = 4
		sb.content_margin_right = 4
		badge.add_theme_stylebox_override("normal", sb)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ui.add_child(badge)
	var btn = Button.new()
	btn.name = "Arcade_" + mode
	btn.position = pos
	btn.size = sz
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.pressed.connect(func():
		if not ok:
			_menu_toast("Clear Level 1 to unlock the Arcade")
			return
		if not bool(Progress.data.get("arcade_seen", false)):
			Progress.data["arcade_seen"] = true
			Progress._save()
		btn.disabled = true
		var had_plays = Progress.arcade_plays_left() > 0
		if not had_plays:
			sub.text = "⏳ LOADING AD…"
		ArcadeKit.start(mode, func(started: bool):
			if not started and is_instance_valid(btn):
				btn.disabled = false
				sub.text = "Ad not ready · retry"))
	ui.add_child(btn)

# ── Ortak tam ekran panel ────────────────────────────────────────────────────
func _overlay_panel(ui: CanvasLayer, title_text: String, accent: Color) -> Dictionary:
	var vh = ScreenUtil.viewport_height(self)
	var top = ScreenUtil.safe_top(self)
	var overlay = ColorRect.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.color = Color(0.0, 0.0, 0.02, 0.95)
	ui.add_child(overlay)
	var title = Label.new()
	title.text = title_text
	title.position = Vector2(0, 18 + top)
	title.size = Vector2(480, 40)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", UIFont.title(3))
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", accent.lightened(0.3))
	title.add_theme_color_override("font_shadow_color", Color(accent.r * 0.5, accent.g * 0.5, accent.b * 0.5, 0.8))
	title.add_theme_constant_override("shadow_outline_size", 8)
	overlay.add_child(title)
	var close_bg = ColorRect.new()
	close_bg.size = Vector2(200, 50)
	close_bg.position = Vector2(140, vh - 58)
	close_bg.color = Color(accent.r * 0.2, accent.g * 0.2, accent.b * 0.25, 1.0)
	overlay.add_child(close_bg)
	var close_btn = Button.new()
	close_btn.text = "✕  CLOSE"
	close_btn.size = Vector2(200, 50)
	close_btn.position = Vector2(140, vh - 58)
	close_btn.flat = true
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.add_theme_font_override("font", UIFont.title(2))
	close_btn.add_theme_font_size_override("font_size", 16)
	close_btn.add_theme_color_override("font_color", accent.lightened(0.3))
	close_btn.pressed.connect(func(): overlay.queue_free())
	overlay.add_child(close_btn)
	return {"overlay": overlay, "vh": vh, "top": top}

# Play Games butonu (BOARD / AWARDS panellerinin altında, CLOSE'un solunda)
func _add_play_games_button(overlay: Control, vh: float, text: String, cb: Callable) -> void:
	if not PlayGames.available():
		return
	for c in overlay.get_children():
		if (c is ColorRect or c is Button) and c.position.y == vh - 58 and c.position.x == 140:
			c.position.x = 250
			c.size.x = 200
	var bg = ColorRect.new()
	bg.size = Vector2(200, 50)
	bg.position = Vector2(30, vh - 58)
	bg.color = Color(0.05, 0.25, 0.12, 1.0)
	overlay.add_child(bg)
	var b = Button.new()
	b.text = text
	b.size = Vector2(200, 50)
	b.position = Vector2(30, vh - 58)
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", UIFont.title(2))
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_color_override("font_color", Color(0.5, 1.0, 0.6))
	b.pressed.connect(cb)
	overlay.add_child(b)

# ── Günlük ödül ──────────────────────────────────────────────────────────────
func _show_daily_reward(ui: CanvasLayer) -> void:
	if ui.get_node_or_null("DailyReward"):
		return
	var st = Progress.daily_reward_state()
	var vh = ScreenUtil.viewport_height(self)
	var overlay = ColorRect.new()
	overlay.name = "DailyReward"
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.color = Color(0.0, 0.0, 0.03, 0.85)
	ui.add_child(overlay)
	var box_y = vh * 0.5 - 200
	var box = Panel.new()
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.05, 0.13, 0.98)
	sb.border_color = Color(0.4, 1.0, 0.55, 0.8)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(18)
	sb.shadow_color = Color(0.3, 1.0, 0.5, 0.25)
	sb.shadow_size = 18
	box.add_theme_stylebox_override("panel", sb)
	box.position = Vector2(24, box_y)
	box.size = Vector2(432, 400)
	overlay.add_child(box)
	var title = Label.new()
	title.text = "🎁 DAILY REWARD"
	title.position = Vector2(0, 18)
	title.size = Vector2(432, 36)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", UIFont.title(3))
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(0.6, 1.0, 0.7))
	box.add_child(title)
	var sub = Label.new()
	sub.text = Lang.t("Come back every day. Day 7: big bonus + GOLDEN trail!") if not Progress.owns_trail("golden") else "Come back every day for bigger rewards!"
	sub.position = Vector2(0, 56)
	sub.size = Vector2(432, 20)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", Color(0.75, 0.8, 0.95))
	box.add_child(sub)
	var cur_day = int(st["day"])
	for i in 7:
		var day = i + 1
		var big = day == 7
		var tw_ = 92.0 if not big else 192.0
		var col_i = i % 4
		var row_i = i / 4
		var tx = 24 + col_i * 98
		var ty = 92 + row_i * 104
		if big:
			tx = 24 + 2 * 98
		var claimed = day < cur_day or (day == cur_day and not st["available"])
		var today = day == cur_day and st["available"]
		var tile = Panel.new()
		var tsb = StyleBoxFlat.new()
		tsb.bg_color = Color(0.1, 0.3, 0.14, 1.0) if today else (Color(0.08, 0.08, 0.14, 1.0) if not claimed else Color(0.05, 0.12, 0.08, 1.0))
		tsb.border_color = Color(0.5, 1.0, 0.6) if today else Color(0.25, 0.3, 0.45, 0.8)
		tsb.set_border_width_all(3 if today else 1)
		tsb.set_corner_radius_all(12)
		tile.add_theme_stylebox_override("panel", tsb)
		tile.position = Vector2(tx, ty)
		tile.size = Vector2(tw_, 94)
		box.add_child(tile)
		var dl = Label.new()
		dl.text = Lang.t("DAY %d") % day
		dl.position = Vector2(0, 6)
		dl.size = Vector2(tw_, 18)
		dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		dl.add_theme_font_override("font", UIFont.title(1))
		dl.add_theme_font_size_override("font_size", 11)
		dl.add_theme_color_override("font_color", Color(0.8, 0.85, 1.0))
		tile.add_child(dl)
		var al = Label.new()
		al.text = ("✓" if claimed else "💰\n%d" % Progress.DAILY_REWARDS[i]) + ("" if not big or claimed else "  ✨")
		al.position = Vector2(0, 26)
		al.size = Vector2(tw_, 60)
		al.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		al.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		al.add_theme_font_size_override("font_size", 18 if not claimed else 30)
		al.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3) if not claimed else Color(0.5, 1.0, 0.6))
		tile.add_child(al)
	var amount = int(st["amount"])
	var bot_y = 316.0
	var close_overlay = func(): overlay.queue_free()
	if st["available"]:
		var claim = Button.new()
		claim.text = Lang.t("CLAIM %d") % amount
		claim.position = Vector2(24, bot_y)
		claim.size = Vector2(186, 56)
		claim.focus_mode = Control.FOCUS_NONE
		claim.add_theme_font_override("font", UIFont.title(2))
		claim.add_theme_font_size_override("font_size", 17)
		box.add_child(claim)
		var dbl = Button.new()
		dbl.text = Lang.t("🎬 CLAIM x2 (%d)") % (amount * 2)
		dbl.position = Vector2(222, bot_y)
		dbl.size = Vector2(186, 56)
		dbl.focus_mode = Control.FOCUS_NONE
		dbl.add_theme_font_override("font", UIFont.title(2))
		dbl.add_theme_font_size_override("font_size", 15)
		dbl.add_theme_color_override("font_color", Color(0.6, 1.0, 0.6))
		box.add_child(dbl)
		var done = func(got: int):
			SoundManager.play_sfx("trophy", -4.0)
			Progress.toast("🎁", "DAILY REWARD", Lang.t("+%d COINS") % got)
			overlay.queue_free()
			_rebuild_menu()
		claim.pressed.connect(func(): done.call(Progress.claim_daily_reward(1)))
		dbl.pressed.connect(func():
			dbl.disabled = true
			AdManager.show_rewarded_ad(func(earned: bool):
				if earned:
					done.call(Progress.claim_daily_reward(2))
				else:
					dbl.disabled = false
					dbl.text = "Ad not ready"))
	else:
		var ok = Button.new()
		ok.text = "SEE YOU TOMORROW"
		ok.position = Vector2(76, bot_y)
		ok.size = Vector2(280, 56)
		ok.focus_mode = Control.FOCUS_NONE
		ok.add_theme_font_override("font", UIFont.title(2))
		ok.add_theme_font_size_override("font_size", 16)
		ok.pressed.connect(close_overlay)
		box.add_child(ok)
	AnalyticsManager.design_event("Daily:Open")

func _rebuild_menu() -> void:
	# Menü üst çubuğundaki hap/rozetlerin güncel hâli için sahneyi yeniden kur
	get_tree().reload_current_scene()

# ── Mağaza ───────────────────────────────────────────────────────────────────
func _show_shop(ui: CanvasLayer) -> void:
	var accent = Color(0.35, 0.9, 1.0)
	var p = _overlay_panel(ui, "🛍️ SHOP", accent)
	var overlay: Control = p["overlay"]
	var vh: float = p["vh"]
	var top: float = p["top"]
	var wallet_lbl = Label.new()
	wallet_lbl.position = Vector2(0, 58 + top)
	wallet_lbl.size = Vector2(480, 24)
	wallet_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wallet_lbl.add_theme_font_override("font", UIFont.title(2))
	wallet_lbl.add_theme_font_size_override("font_size", 16)
	wallet_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	wallet_lbl.text = Lang.t("💰 %d COINS") % Progress.wallet()
	overlay.add_child(wallet_lbl)
	var scroll = TouchScroll.new()
	scroll.position = Vector2(0, 90 + top)
	scroll.size = Vector2(480, vh - 90 - top - 66)
	overlay.add_child(scroll)
	var root = Control.new()
	scroll.content.add_child(root)
	# Lambda'lar yerel değişkeni KOPYA yakalar: yenileme fonksiyonu sözlükte paylaşılır
	var ctx := {"refresh": func(): pass}
	var y = 0.0
	y = _shop_section(root, y, "FREE COINS  ·  every ad you watch pays")
	var ad_card = _card_base(root, Vector2(18, y), 76)
	ad_card[0].size = Vector2(444, 76)
	ad_card[0].get_node("Hit").size = Vector2(444, 76)
	var ad_sb: StyleBoxFlat = ad_card[1]
	ad_sb.border_color = Color(0.4, 1.0, 0.55, 0.85)
	ad_sb.bg_color = Color(0.04, 0.14, 0.08, 1.0)
	var ad_name: Label = ad_card[2]
	ad_name.text = "🎬  WATCH AN AD"
	ad_name.position = Vector2(18, 14)
	ad_name.size = Vector2(220, 22)
	ad_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	ad_name.add_theme_font_size_override("font_size", 15)
	ad_name.add_theme_color_override("font_color", Color(0.6, 1.0, 0.7))
	var ad_hint = Label.new()
	ad_hint.text = "Get coins for trails and heroes"
	ad_hint.position = Vector2(18, 40)
	ad_hint.size = Vector2(250, 20)
	ad_hint.add_theme_font_size_override("font_size", 12)
	ad_hint.add_theme_color_override("font_color", Color(0.7, 0.8, 0.75))
	ad_card[0].add_child(ad_hint)
	var ad_btn: Button = ad_card[3]
	ad_btn.position = Vector2(284, 18)
	ad_btn.size = Vector2(146, 40)
	ad_btn.text = "+%d 💰" % AdManager.AD_BONUS_COINS
	ad_btn.add_theme_font_size_override("font_size", 17)
	ad_btn.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	ad_btn.pressed.connect(func():
		if ad_btn.disabled:
			return
		ad_btn.disabled = true
		ad_btn.text = "LOADING..."
		AnalyticsManager.design_event("Shop:WatchAd")
		# Coin'i AdManager verir (her izlenen reklam +10); burada yalnızca buton/sayaç güncellenir
		AdManager.show_rewarded_ad(func(earned: bool):
			ad_btn.disabled = false
			ad_btn.text = "+%d 💰" % AdManager.AD_BONUS_COINS
			if earned:
				SoundManager.play_sfx("trophy", -4.0)
				ctx["refresh"].call()
			else:
				_menu_toast("No ad available right now. Try again soon!")))
	y += 90
	y = _shop_section(root, y, "TRAILS  ·  leave a mark as you fly")
	var trails = Progress.TRAILS
	var armed := {"id": ""}
	var cards := []
	for i in trails.size():
		var t = trails[i]
		var cx = 18 + (i % 3) * 150
		var cy = y + (i / 3) * 150
		cards.append(_trail_card(root, Vector2(cx, cy), t, armed, func(): ctx["refresh"].call()))
	y += ceil(trails.size() / 3.0) * 150 + 10
	y = _shop_section(root, y, "HEROES  ·  or unlock them with ads")
	var hero_cols = {HeroManager.BLAZE_ID: Color(1.0, 0.45, 0.05), HeroManager.POLARIS_ID: Color(0.72, 0.42, 1.0), HeroManager.FERRO_ID: Color(1.0, 0.78, 0.2)}
	var hi = 0
	for hid in [HeroManager.BLAZE_ID, HeroManager.POLARIS_ID, HeroManager.FERRO_ID]:
		cards.append(_hero_card(root, Vector2(18 + hi * 150, y), hid, hero_cols[hid], armed, func(): ctx["refresh"].call()))
		hi += 1
	y += 170
	root.custom_minimum_size = Vector2(480, y)
	root.size = Vector2(480, y)
	ctx["refresh"] = func():
		wallet_lbl.text = Lang.t("💰 %d COINS") % Progress.wallet()
		for c in cards:
			c.call()
	ctx["refresh"].call()
	scroll._ignore_input(root)
	overlay.tree_exited.connect(func(): if is_inside_tree(): _rebuild_menu())
	AnalyticsManager.design_event("Shop:Open")

func _shop_section(root: Control, y: float, text: String) -> float:
	var l = Label.new()
	l.text = text
	l.position = Vector2(20, y)
	l.size = Vector2(440, 22)
	l.add_theme_font_override("font", UIFont.title(1))
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", Color(0.65, 0.75, 1.0, 0.9))
	root.add_child(l)
	return y + 28

func _card_base(root: Control, pos: Vector2, h: float) -> Array:
	var card = Panel.new()
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.15, 1.0)
	sb.border_color = Color(0.25, 0.3, 0.45, 0.8)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	card.add_theme_stylebox_override("panel", sb)
	card.position = pos
	card.size = Vector2(140, h)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(card)
	var name_lbl = Label.new()
	name_lbl.position = Vector2(0, 6)
	name_lbl.size = Vector2(140, 18)
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.add_theme_font_override("font", UIFont.title(1))
	name_lbl.add_theme_font_size_override("font_size", 12)
	card.add_child(name_lbl)
	var btn = Button.new()
	btn.position = Vector2(10, h - 40)
	btn.size = Vector2(120, 32)
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_override("font", UIFont.title(1))
	btn.add_theme_font_size_override("font_size", 13)
	card.add_child(btn)
	# Kartın tamamı dokunulabilir (yalnızca alttaki küçük fiyat butonu değil): görünmez,
	# kartı kaplayan buton en sona eklenir; TouchScroll en üstteki butonu seçtiği için kazanır.
	var hit = Button.new()
	hit.flat = true
	hit.focus_mode = Control.FOCUS_NONE
	hit.position = Vector2.ZERO
	hit.size = card.size
	hit.name = "Hit"
	hit.pressed.connect(func():
		if not btn.disabled:
			btn.pressed.emit())
	card.add_child(hit)
	return [card, sb, name_lbl, btn]

func _trail_card(root: Control, pos: Vector2, t: Dictionary, armed: Dictionary, on_change: Callable) -> Callable:
	var parts = _card_base(root, pos, 140)
	var sb: StyleBoxFlat = parts[1]
	var name_lbl: Label = parts[2]
	var btn: Button = parts[3]
	name_lbl.text = t["name"]
	var id: String = t["id"]
	if id != "none":
		var prev = Node2D.new()
		prev.set_script(load("res://scripts/TrailPreview.gd"))
		prev.position = Vector2(70, 62)
		parts[0].add_child(prev)
		prev.setup(id)
	else:
		var x = Label.new()
		x.text = "—"
		x.position = Vector2(0, 40)
		x.size = Vector2(140, 40)
		x.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		x.add_theme_font_size_override("font_size", 26)
		x.add_theme_color_override("font_color", Color(0.5, 0.5, 0.6))
		parts[0].add_child(x)
	btn.pressed.connect(func():
		if Progress.owns_trail(id):
			Progress.equip_trail(id)
			SoundManager.play_sfx("beam_in", -10.0)
		elif int(t["price"]) < 0:
			_menu_toast("Claim Day 7 of the daily reward to unlock")
		elif armed["id"] != id:
			armed["id"] = id
		elif Progress.buy_trail(id):
			armed["id"] = ""
			SoundManager.play_sfx("trophy", -4.0)
			Progress.toast("✨", "NEW TRAIL", t["name"])
		else:
			armed["id"] = ""
			_menu_toast("Not enough coins. Play levels or claim daily rewards!")
		on_change.call())
	return func():
		var owned = Progress.owns_trail(id)
		var eq = Progress.current_trail() == id
		sb.border_color = Color(0.4, 1.0, 0.6) if eq else (Color(1.0, 0.85, 0.3) if armed["id"] == id else Color(0.25, 0.3, 0.45, 0.8))
		name_lbl.add_theme_color_override("font_color", Color(1, 1, 1) if owned else Color(0.7, 0.75, 0.9))
		if eq:
			btn.text = "✓ EQUIPPED"
		elif owned:
			btn.text = "EQUIP"
		elif int(t["price"]) < 0:
			btn.text = "🎁 DAY 7"
		elif armed["id"] == id:
			btn.text = "TAP TO BUY"
		else:
			btn.text = "💰 %d" % int(t["price"])
		btn.add_theme_color_override("font_color", Color(0.5, 1.0, 0.6) if eq else (Color(1.0, 0.85, 0.3) if not owned else Color(0.8, 0.9, 1.0)))

func _hero_card(root: Control, pos: Vector2, hid: int, col: Color, armed: Dictionary, on_change: Callable) -> Callable:
	var parts = _card_base(root, pos, 160)
	var sb: StyleBoxFlat = parts[1]
	var name_lbl: Label = parts[2]
	var btn: Button = parts[3]
	name_lbl.text = HeroManager.HERO_NAMES[hid].to_upper()
	name_lbl.add_theme_color_override("font_color", col)
	var hv = Node2D.new()
	hv.set_script(load("res://scripts/PlayerVisual.gd"))
	hv.preview_hero = hid
	hv.position = Vector2(70, 72)
	parts[0].add_child(hv)
	var key = "hero%d" % hid
	btn.pressed.connect(func():
		if HeroManager.is_ad_hero_unlocked(hid):
			HeroManager.save_hero(hid)
			HeroManager.selected_hero = hid
		elif armed["id"] != key:
			armed["id"] = key
		elif Progress.buy_hero(hid):
			armed["id"] = ""
			HeroManager.save_hero(hid)
			HeroManager.selected_hero = hid
			SoundManager.play_sfx("trophy", -4.0)
			Progress.toast("🦸", "HERO UNLOCKED", HeroManager.HERO_NAMES[hid].to_upper())
		else:
			armed["id"] = ""
			_menu_toast("Not enough coins. Or unlock with 3 ads from the hero card!")
		on_change.call())
	return func():
		var owned = HeroManager.is_ad_hero_unlocked(hid)
		var sel = owned and HeroManager.get_hero() == hid
		sb.border_color = Color(0.4, 1.0, 0.6) if sel else (Color(1.0, 0.85, 0.3) if armed["id"] == key else Color(col.r, col.g, col.b, 0.5))
		hv.modulate = Color(1, 1, 1) if owned else Color(0.75, 0.75, 0.8)
		if sel:
			btn.text = "✓ SELECTED"
		elif owned:
			btn.text = "SELECT"
		elif armed["id"] == key:
			btn.text = "TAP TO BUY"
		else:
			btn.text = "💰 %d" % HeroManager.COIN_PRICE
		btn.add_theme_color_override("font_color", Color(0.5, 1.0, 0.6) if sel else Color(1.0, 0.85, 0.3))
