class_name OnlineBoard
extends ColorRect

const ScreenUtil = preload("res://scripts/ScreenUtil.gd")

# Oyun içi çevrimiçi sıralama ekranı (kendi sunucumuz, Online autoload). Sade düzen:
#   üstte 3 oyun: 🎯 CAMPAIGN (normal oyun) · ⚡ DASH · 🌀 VORTEX
#   altında dönem: TODAY (varsayılan) · WEEK · MONTH · SEASON (çeyrek)
#   tek satır bilgi (kalan süre + ilk 3'ün ödülü) ve sıralamanın neye göre olduğu
#   liste: sıra · ad · skor; en altta oyuncunun kendi satırı. Ad değiştirme ⚙ SETTINGS'te.
# Kullanım: OnlineBoard.open(ui_katmanı, "dash")

const BOARD_TABS := [
	{"id": "campaign", "label": "🎯 CAMPAIGN", "col": Color(0.3, 0.85, 1.0),
		"how": "Your best points on each level add up · replay levels to climb"},
	{"id": "dash", "label": "⚡ DASH", "col": Color(1.0, 0.4, 0.45), "how": "Your longest Polarity Dash run counts"},
	{"id": "vortex", "label": "🌀 VORTEX", "col": Color(0.4, 0.95, 0.85), "how": "Your best Magnet Vortex score counts"},
]
const PERIOD_TABS := [
	{"id": "day", "label": "TODAY"},
	{"id": "week", "label": "WEEK"},
	{"id": "month", "label": "MONTH"},
	{"id": "quarter", "label": "SEASON"},
]
const CACHE_SEC := 30.0

var board: String = "campaign"
var period: String = "day"
var _vh: float = 854.0
var _top: float = 0.0
var _board_btns: Dictionary = {}
var _period_btns: Dictionary = {}
var _info: Label
var _how: Label
var _scroll: TouchScroll
var _me_row: Control
var _profile: Label
var _status: Label
var _retry_btn: Button
var _req_id: int = 0
var _cache: Dictionary = {}   # "board/period" -> {"t": sn, "data": Dictionary}

static func open(parent: Node, start_board: String = "") -> OnlineBoard:
	var b = OnlineBoard.new()
	if start_board in ["campaign", "dash", "vortex"]:
		b.board = start_board
	parent.add_child(b)
	return b

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color(0.01, 0.01, 0.04, 1.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_vh = ScreenUtil.viewport_height(self)
	_top = ScreenUtil.safe_top(self)
	AnalyticsManager.design_event("Online:BoardOpen:%s" % board.capitalize())
	_build()
	Online.profile_changed.connect(_refresh_profile)
	_select(board, period)
	if Online.needs_name_prompt():
		var d = NameDialog.new()
		d.welcome = true
		d.closed.connect(func(changed: bool):
			if changed:
				_cache.clear()
				_select(board, period)
			_refresh_profile())
		add_child(d)

# ── Yerleşim ────────────────────────────────────────────────────────────────
func _build() -> void:
	var title = _label("🏆 LEADERBOARD", Vector2(0, 12 + _top), Vector2(480, 38), 24, Color(1.0, 0.85, 0.3), 3)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_shadow_color", Color(0.5, 0.3, 0.0, 0.8))
	title.add_theme_constant_override("shadow_outline_size", 8)
	_profile = _label("", Vector2(20, 52 + _top), Vector2(440, 22), 12, Color(0.75, 0.82, 1.0), 1)
	_profile.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_profile.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_profile.clip_text = true
	var x := 15.0
	for t in BOARD_TABS:
		var b = _tab(t["label"], Vector2(x, 82 + _top), Vector2(146, 46), t["col"], func(): _select(t["id"], period))
		b.add_theme_font_size_override("font_size", 13)
		_board_btns[t["id"]] = b
		x += 152.0
	x = 24.0
	for p in PERIOD_TABS:
		var b = _tab(p["label"], Vector2(x, 136 + _top), Vector2(104, 32), Color(0.85, 0.9, 1.0), func(): _select(board, p["id"]))
		b.add_theme_font_size_override("font_size", 11)
		_period_btns[p["id"]] = b
		x += 110.0
	_info = _label("", Vector2(20, 176 + _top), Vector2(440, 18), 11, Color(0.8, 0.85, 1.0), 1)
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_how = _label("", Vector2(20, 196 + _top), Vector2(440, 16), 10, Color(0.6, 0.66, 0.85), 1)
	_how.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_scroll = TouchScroll.new()
	_scroll.position = Vector2(0, 222 + _top)
	_scroll.size = Vector2(480, _vh - 222 - _top - 126)
	add_child(_scroll)
	_status = _label("", Vector2(40, 300 + _top), Vector2(400, 120), 15, Color(0.6, 0.65, 0.85), 1)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(400, 0)
	_status.size = Vector2(400, 120)
	_retry_btn = _pill_button("↻ RETRY", Vector2(170, 430 + _top), Vector2(140, 40), Color(0.5, 1.0, 0.6), func():
		_cache.erase(_key())
		_select(board, period))
	_retry_btn.visible = false
	_me_row = Control.new()
	_me_row.position = Vector2(20, _vh - 118)
	_me_row.size = Vector2(440, 50)
	_me_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_me_row)
	var close = _pill_button("✕  CLOSE", Vector2(140, _vh - 60), Vector2(200, 50), Color(1.0, 0.8, 0.3), queue_free)
	close.add_theme_font_size_override("font_size", 16)
	_refresh_profile()

func _refresh_profile() -> void:
	if not is_instance_valid(_profile):
		return
	if not (Online.active and Online.registered()):
		_profile.text = ""
		return
	var bd = Online.badges()
	var medals = ""
	for pair in [["g", "🥇"], ["s", "🥈"], ["b", "🥉"]]:
		if int(bd.get(pair[0], 0)) > 0:
			medals += "   %s %d" % [pair[1], int(bd[pair[0]])]
	_profile.text = "👤 " + Online.player_name() + medals

# ── Sekme seçimi ve veri ────────────────────────────────────────────────────
func _key() -> String:
	return board + "/" + period

func _tab_info(id: String) -> Dictionary:
	for t in BOARD_TABS:
		if t["id"] == id:
			return t
	return BOARD_TABS[0]

func _select(b: String, p: String) -> void:
	board = b
	period = p
	for id in _board_btns:
		_style_tab(_board_btns[id], id == board, _tab_info(id)["col"])
	for id in _period_btns:
		_style_tab(_period_btns[id], id == period, Color(0.85, 0.9, 1.0))
	_clear_list()
	_info.text = ""
	_how.text = _tab_info(board)["how"]
	_retry_btn.visible = false
	if not Online.active:
		_show_status("Online leaderboard is unavailable right now.", false)
		_set_me_row(null)
		return
	var c = _cache.get(_key())
	if c and Time.get_ticks_msec() / 1000.0 - float(c["t"]) < CACHE_SEC:
		_show_data(c["data"])
		return
	_show_status("Loading…", false)
	_req_id += 1
	var rid = _req_id
	var want = _key()
	Online.fetch_board(board, period, func(ok: bool, data: Dictionary):
		if not is_instance_valid(self) or rid != _req_id or want != _key():
			return
		if ok:
			_cache[want] = {"t": Time.get_ticks_msec() / 1000.0, "data": data}
			_show_data(data)
		else:
			var waiting = str(data.get("error", "")) == "not_registered"
			_show_status("Connecting to the leaderboard…" if waiting else "Can't reach the leaderboard.\nCheck your connection.", true)
			_set_me_row(null))

func _show_data(d: Dictionary) -> void:
	_status.text = ""
	var rw = d.get("rewards", [0, 0, 0])
	_info.text = Lang.t("⏳ %s left   ·   Top 3 win 💰 %d / %d / %d") % [_fmt_duration(int(d.get("ends_in", 0))), int(rw[0]), int(rw[1]), int(rw[2])]
	var entries: Array = d.get("entries", [])
	if entries.is_empty():
		_show_status(_empty_hint(), false)
	var y := 0.0
	for e in entries:
		_scroll.add_content(_row(e, Vector2(20, y)))
		y += 48.0
	var me = d.get("me")
	_set_me_row(me if typeof(me) == TYPE_DICTIONARY else null)

func _empty_hint() -> String:
	match board:
		"campaign": return "No scores yet.\nClear any level to get on the board!"
		"dash": return "No runs yet.\nPlay ⚡ POLARITY DASH to take #1!"
		_: return "No scores yet.\nPlay 🌀 MAGNET VORTEX to take #1!"

func _set_me_row(me) -> void:
	for c in _me_row.get_children():
		c.queue_free()
	if me == null:
		if Online.active and Online.registered():
			var l = _label("You're not on this board yet. Play to join!", Vector2(0, 14), Vector2(440, 22), 12, Color(0.65, 0.7, 0.9), 1)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.reparent(_me_row, false)
		return
	_me_row.add_child(_row(me, Vector2(0, 0), true))

func _show_status(text: String, retry: bool) -> void:
	_status.text = text
	_retry_btn.visible = retry

func _clear_list() -> void:
	for c in _scroll.content.get_children():
		c.queue_free()
	_scroll.set("_offset", 0.0)

# ── Satır: sıra · ad · skor ─────────────────────────────────────────────────
func _row(e: Dictionary, pos: Vector2, pinned: bool = false) -> Control:
	var rank = int(e.get("rank", 0))
	var me = bool(e.get("me", false)) or pinned
	var top3 = rank >= 1 and rank <= 3
	var p = Panel.new()
	p.position = pos
	p.size = Vector2(440, 42)
	var sb = StyleBoxFlat.new()
	var gold = Color(1.0, 0.8, 0.25)
	sb.bg_color = Color(0.1, 0.16, 0.3, 0.98) if me else (Color(0.12, 0.1, 0.03, 0.95) if top3 else Color(0.06, 0.06, 0.13, 0.9))
	sb.border_color = Color(0.4, 0.85, 1.0, 0.95) if me else (Color(gold.r, gold.g, gold.b, 0.55) if top3 else Color(0.2, 0.2, 0.3, 0.6))
	sb.set_border_width_all(1)
	sb.border_width_left = 4
	sb.set_corner_radius_all(10)
	p.add_theme_stylebox_override("panel", sb)
	var medals = ["🥇", "🥈", "🥉"]
	var rk = _label(medals[rank - 1] if top3 else "#%d" % rank, Vector2(6, 0), Vector2(52, 42), 18 if top3 else 13, Color(0.8, 0.85, 1.0), 1)
	rk.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rk.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rk.reparent(p, false)
	var nm = (Lang.t("YOU · %s") % str(e.get("name", ""))) if pinned else str(e.get("name", ""))
	var name_lbl = _label(nm, Vector2(62, 0), Vector2(240, 42), 14, Color(0.55, 0.95, 1.0) if me else Color(0.92, 0.94, 1.0), 1)
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_lbl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # oyuncu adı çevrilmesin
	name_lbl.clip_text = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.reparent(p, false)
	var val = _label(fmt_value(board, int(e.get("value", 0))), Vector2(290, 0), Vector2(140, 42), 15, gold if top3 else Color(0.85, 0.88, 1.0), 2)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	val.reparent(p, false)
	return p

static func fmt_value(b: String, v: int) -> String:
	match b:
		"campaign": return Lang.t("%s pts") % _thousands(v)
		"dash": return _thousands(v) + " m"
	return _thousands(v)

static func _thousands(v: int) -> String:
	var s = str(abs(v))
	var out = ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if v < 0 else "") + s + out

static func _fmt_duration(sec: int) -> String:
	if sec >= 86400:
		return Lang.t("%dd %dh") % [sec / 86400, (sec % 86400) / 3600]
	if sec >= 3600:
		return Lang.t("%dh %dm") % [sec / 3600, (sec % 3600) / 60]
	return Lang.t("%dm") % max(1, sec / 60)

# ── Küçük yardımcılar ───────────────────────────────────────────────────────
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

func _tab(text: String, pos: Vector2, sz: Vector2, col: Color, cb: Callable) -> Button:
	var b = Button.new()
	b.text = text
	b.position = pos
	b.size = sz
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", UIFont.title(1))
	b.pressed.connect(cb)
	add_child(b)
	_style_tab(b, false, col)
	return b

func _style_tab(b: Button, on: bool, col: Color) -> void:
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(col.r * 0.32, col.g * 0.32, col.b * 0.38, 1.0) if on else Color(0.05, 0.05, 0.1, 0.95)
	sb.border_color = Color(col.r, col.g, col.b, 1.0 if on else 0.3)
	sb.set_border_width_all(2 if on else 1)
	sb.set_corner_radius_all(9)
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var fc = col.lightened(0.25) if on else Color(col.r, col.g, col.b, 0.6)
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(st, fc)

func _pill_button(text: String, pos: Vector2, sz: Vector2, col: Color, cb: Callable) -> Button:
	var b = _tab(text, pos, sz, col, cb)
	_style_tab(b, true, col)
	b.add_theme_font_override("font", UIFont.title(2))
	return b
