class_name ArcadeHUD
extends CanvasLayer

# ARCADE modlarının ortak arayüzü: üst çubuk (duraklat, ana değer, yan değer), tanıtım kartı,
# duraklatma paneli, sonuç paneli ve uçan yazılar. Oyun düğümü bunu ekler ve set_* ile günceller.

const ScreenUtil = preload("res://scripts/ScreenUtil.gd")

signal paused_changed(paused: bool)

var mode: String = "dash"
var accent: Color = Color(1, 0.4, 0.4)
var vh: float = 854.0
var top: float = 0.0
var main_lbl: Label
var sub_lbl: Label
var right_lbl: Label
var _pause_btn: Button
var _pause_panel: Control = null
var _intro: Control = null
var _result: Control = null
var _music: AudioStreamPlayer

func setup(m: String) -> ArcadeHUD:
	mode = m
	accent = ArcadeKit.COLORS[m]
	return self

func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	LevelTransition.fade_in()   # geçişin siyah perdesini kaldır (yoksa oyun siyah ekranın arkasında kalır)
	vh = ScreenUtil.viewport_height(get_parent())
	top = ScreenUtil.safe_top(get_parent())
	var bar = ColorRect.new()
	bar.position = Vector2(0, 0)
	bar.size = Vector2(480, 64 + top)
	bar.color = Color(0, 0, 0.04, 0.55)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	_pause_btn = _button("II", Vector2(10, 10 + top), Vector2(46, 44), Color(0.8, 0.85, 1.0), toggle_pause)
	_pause_btn.add_theme_font_size_override("font_size", 16)
	main_lbl = _label("", Vector2(80, 4 + top), Vector2(320, 40), 28, Color(1, 1, 1), 2)
	main_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	main_lbl.add_theme_color_override("font_shadow_color", Color(accent.r, accent.g, accent.b, 0.7))
	main_lbl.add_theme_constant_override("shadow_outline_size", 8)
	sub_lbl = _label("", Vector2(80, 42 + top), Vector2(320, 18), 10, Color(accent.r, accent.g, accent.b, 0.9), 2)
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right_lbl = _label("", Vector2(380, 14 + top), Vector2(92, 32), 16, Color(1.0, 0.85, 0.3), 1)
	right_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_music = AudioStreamPlayer.new()
	# Modun kendi müziği (Downloads'tan gelen parçalar; ~2 dk'ya kısaltılıp 96 kbps MP3: ikisi toplam ~2,7 MB)
	_music.stream = load("res://audio/arcade_%s.mp3" % mode)
	_music.volume_db = -10.0
	_music.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_music)
	if SoundManager.is_on() and _music.stream:
		_music.play()
	_music.finished.connect(func():
		if SoundManager.is_on():
			_music.play())

func set_main(t: String) -> void:
	main_lbl.text = t

func set_sub(t: String) -> void:
	sub_lbl.text = t

func set_right(t: String) -> void:
	right_lbl.text = t

func is_paused() -> bool:
	return _pause_panel != null

# ── Duraklatma ─────────────────────────────────────────────────────────────
func toggle_pause() -> void:
	if _result != null:
		return
	if _pause_panel:
		_pause_panel.queue_free()
		_pause_panel = null
		get_tree().paused = false
		paused_changed.emit(false)
		return
	get_tree().paused = true
	paused_changed.emit(true)
	_pause_panel = _dim()
	var t = _label("PAUSED", Vector2(0, vh * 0.5 - 140), Vector2(480, 50), 34, Color(1, 1, 1), 6)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.reparent(_pause_panel, false)
	_button("▶  RESUME", Vector2(110, vh * 0.5 - 60), Vector2(260, 58), Color(0.4, 1.0, 0.6), toggle_pause).reparent(_pause_panel, false)
	_button("⌂  MAIN MENU", Vector2(110, vh * 0.5 + 12), Vector2(260, 52), Color(0.75, 0.8, 1.0), func():
		AnalyticsManager.design_event("Arcade:%s:Quit" % mode.capitalize())
		go_menu()).reparent(_pause_panel, false)
	_button("❓  HOW TO PLAY", Vector2(110, vh * 0.5 + 76), Vector2(260, 48), Color(0.9, 0.85, 0.5), func():
		HowTo.overlay(_pause_panel, mode)).reparent(_pause_panel, false)

func go_menu() -> void:
	get_tree().paused = false
	LevelTransition.flash_and_load("res://scenes/MainMenu.tscn")

# ── Tanıtım (ilk dokunuşa kadar) ───────────────────────────────────────────
# İlk 3 oyunda ayrıntılı "HOW TO PLAY" kartı; sonra kısa başlık + "❓ HOW TO PLAY" butonu.
const HOWTO_FULL_TIMES := 3
const SUMMARY := {
	"dash": "Tap to flip RED ↔ BLUE · match the gates · dodge the sparks",
	"vortex": "Hold & drag · feed the vortex · lift your finger to throw bombs",
}

func show_intro(_m: String = "") -> void:
	_intro = Control.new()
	_intro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_intro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_intro)
	var seen_all = Progress.data.get("howto_seen", {})
	if typeof(seen_all) != TYPE_DICTIONARY:
		seen_all = {}
	var seen = int(seen_all.get(mode, 0))
	seen_all[mode] = seen + 1
	Progress.data["howto_seen"] = seen_all
	Progress._save()
	var hint_y: float
	if seen < HOWTO_FULL_TIMES:
		var c = HowTo.card(mode)
		var y0 = max(top + 72.0, (vh - c.size.y - 50.0) * 0.5)
		c.position = Vector2(20, y0)
		_intro.add_child(c)
		hint_y = y0 + c.size.y + 10
	else:
		var y0 = vh * 0.5 - 120
		var card = Panel.new()
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.position = Vector2(40, y0)
		card.size = Vector2(400, 150)
		card.add_theme_stylebox_override("panel", _card_style(0.9))
		_intro.add_child(card)
		var t = _label("%s %s" % [ArcadeKit.ICONS[mode], ArcadeKit.TITLES[mode]], Vector2(0, 18), Vector2(400, 34), 22, accent.lightened(0.3), 4)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t.reparent(card, false)
		var l = _label(SUMMARY[mode], Vector2(20, 58), Vector2(360, 40), 12, Color(0.85, 0.88, 1.0), 1)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(360, 0)
		l.size = Vector2(360, 40)
		l.reparent(card, false)
		var hb = _button("❓  HOW TO PLAY", Vector2(110, 100), Vector2(180, 36), Color(0.75, 0.8, 1.0), func():
			HowTo.overlay(self, mode))
		hb.add_theme_font_size_override("font_size", 12)
		hb.reparent(card, false)
		hint_y = y0 + 166
	var h = _label("TAP ANYWHERE TO START" if mode == "dash" else "TOUCH ANYWHERE TO START", Vector2(0, hint_y), Vector2(480, 30), 17, Color(1, 1, 1), 4)
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	h.add_theme_constant_override("outline_size", 6)
	h.reparent(_intro, false)
	var tw = h.create_tween().set_loops()
	tw.tween_property(h, "modulate:a", 0.3, 0.55)
	tw.tween_property(h, "modulate:a", 1.0, 0.55)

func hide_intro() -> void:
	if _intro:
		var n = _intro
		_intro = null
		var tw = n.create_tween()
		tw.tween_property(n, "modulate:a", 0.0, 0.25)
		tw.tween_callback(n.queue_free)

# ── Sonuç paneli ───────────────────────────────────────────────────────────
# d: title, value, best, new_best, coins, extra, can_continue, on_continue (Callable)
func show_result(d: Dictionary) -> void:
	if _result:
		_result.queue_free()
	_pause_btn.visible = false
	_result = _dim()
	var cw = 400.0
	var ch = 420.0
	var y0 = max(80.0 + top, vh * 0.5 - ch * 0.5 - 20)
	var card = Panel.new()
	card.position = Vector2(40, y0)
	card.size = Vector2(cw, ch)
	card.add_theme_stylebox_override("panel", _card_style(0.97))
	_result.add_child(card)
	var title = _label(str(d.get("title", "GAME OVER")), Vector2(0, 18), Vector2(cw, 30), 18, accent.lightened(0.35), 5)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.reparent(card, false)
	var big = _label(str(d.get("value", "")), Vector2(0, 52), Vector2(cw, 64), 48, Color(1, 1, 1), 2)
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big.add_theme_color_override("font_shadow_color", Color(accent.r, accent.g, accent.b, 0.8))
	big.add_theme_constant_override("shadow_outline_size", 12)
	big.reparent(card, false)
	big.pivot_offset = Vector2(cw * 0.5, 32)
	big.scale = Vector2(0.4, 0.4)
	big.create_tween().tween_property(big, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var nb = bool(d.get("new_best", false))
	var best = _label(("⭐ NEW BEST!" if nb else "BEST  " + str(d.get("best", ""))), Vector2(0, 118), Vector2(cw, 24), 15,
		Color(1.0, 0.85, 0.3) if nb else Color(0.7, 0.75, 0.95), 3)
	best.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	best.reparent(card, false)
	var extra = str(d.get("extra", ""))
	var coins = int(d.get("coins", 0))
	var info = ("💰 +%d coins" % coins) + (("   ·   " + extra) if extra != "" else "")
	var il = _label(info, Vector2(0, 146), Vector2(cw, 22), 13, Color(1.0, 0.88, 0.45), 1)
	il.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	il.reparent(card, false)
	var y = 184.0
	if bool(d.get("can_continue", false)):
		var cb: Callable = d["on_continue"]
		var cont = _button("🎬  CONTINUE", Vector2(30, y), Vector2(cw - 60, 52), Color(0.4, 1.0, 0.6), Callable())
		cont.pressed.connect(func():
			cont.disabled = true
			cont.text = "⏳ LOADING AD…"
			AdManager.show_rewarded_ad(func(earned: bool):
				if not is_instance_valid(cont):
					return
				if earned:
					_close_result()
					cb.call()
				else:
					cont.disabled = false
					cont.text = "Ad not ready · try again"))
		cont.reparent(card, false)
		y += 60.0
	var again = _button(ArcadeKit.play_label(mode).replace("▶ PLAY", "↻ PLAY AGAIN"), Vector2(30, y), Vector2(cw - 60, 52), accent, Callable())
	again.pressed.connect(func():
		again.disabled = true
		ArcadeKit.start(mode, func(ok: bool):
			if not ok and is_instance_valid(again):
				again.disabled = false
				again.text = "Ad not ready · try again"))
	again.reparent(card, false)
	y += 60.0
	_button("🏆 RANK", Vector2(30, y), Vector2(160, 48), Color(1.0, 0.8, 0.3), func():
		OnlineBoard.open(self, mode)).reparent(card, false)
	_button("⌂ MENU", Vector2(cw - 190, y), Vector2(160, 48), Color(0.75, 0.8, 1.0), go_menu).reparent(card, false)
	card.size.y = y + 66
	var sub = _label(ArcadeKit.sub_label(mode), Vector2(0, y + 54), Vector2(cw, 18), 10, Color(0.6, 0.65, 0.85), 1)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.reparent(card, false)
	card.modulate.a = 0.0
	card.create_tween().tween_property(card, "modulate:a", 1.0, 0.25)

func _close_result() -> void:
	if _result:
		_result.queue_free()
		_result = null
	_pause_btn.visible = true

# ── Uçan yazı ──────────────────────────────────────────────────────────────
func float_text(text: String, pos: Vector2, col: Color, size: int = 18, rise: float = 50.0) -> void:
	var l = _label(text, pos - Vector2(120, 14), Vector2(240, 28), size, col, 1)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 5)
	var tw = l.create_tween()
	tw.tween_property(l, "position:y", l.position.y - rise, 0.8).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.8).set_delay(0.3)
	tw.tween_callback(l.queue_free)

# ── Yardımcılar ────────────────────────────────────────────────────────────
func _dim() -> Control:
	var d = ColorRect.new()
	d.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	d.color = Color(0, 0, 0.02, 0.72)
	d.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(d)
	return d

func _card_style(alpha: float) -> StyleBoxFlat:
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.04, 0.1, alpha)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(18)
	sb.shadow_color = Color(accent.r, accent.g, accent.b, 0.3)
	sb.shadow_size = 18
	return sb

func _label(text: String, pos: Vector2, sz: Vector2, fs: int, col: Color, spacing: int) -> Label:
	var l = Label.new()
	l.text = text
	l.position = pos
	l.size = sz
	l.add_theme_font_override("font", UIFont.title(spacing))
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l

func _button(text: String, pos: Vector2, sz: Vector2, col: Color, cb: Callable) -> Button:
	var b = Button.new()
	b.text = text
	b.position = pos
	b.size = sz
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", UIFont.title(2))
	b.add_theme_font_size_override("font_size", 15)
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(col.r * 0.22, col.g * 0.22, col.b * 0.28, 1)
	sb.border_color = Color(col.r, col.g, col.b, 0.9)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_disabled_color"]:
		b.add_theme_color_override(st, col.lightened(0.2))
	if cb.is_valid():
		b.pressed.connect(cb)
	add_child(b)
	return b
