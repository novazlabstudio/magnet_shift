class_name OnlineBoard
extends ColorRect

const ScreenUtil = preload("res://scripts/ScreenUtil.gd")
const Leaderboard = preload("res://scripts/Leaderboard.gd")

# Oyun içi çevrimiçi sıralama ekranı (kendi sunucumuz, Online autoload).
#   Sekmeler: ♾️ ENDLESS · ⚡ DASH · 🌀 VORTEX · 📅 DAILY · 📜 RUNS (cihazdaki kampanya koşuları)
#   Dönemler: TODAY · WEEK · MONTH · SEASON (çeyrek). DAILY yalnızca TODAY (level her gün değişir).
#   Üstte oyuncu adı (✏️ değiştir; ilk değişiklik ücretsiz, sonrakiler ödüllü reklamla) ve rozetler,
#   altta oyuncunun kendi sırası sabit satırda. Dönem sonunda ilk 3'e coin + rozet (sunucu verir).
# Kullanım: OnlineBoard.open(ui_katmanı, "dash")

const BOARD_TABS := [
	{"id": "endless", "label": "♾️ ENDLESS", "col": Color(0.75, 0.5, 1.0)},
	{"id": "dash", "label": "⚡ DASH", "col": Color(1.0, 0.35, 0.35)},
	{"id": "vortex", "label": "🌀 VORTEX", "col": Color(0.3, 0.9, 1.0)},
	{"id": "daily", "label": "📅 DAILY", "col": Color(1.0, 0.7, 0.25)},
	{"id": "runs", "label": "📜 RUNS", "col": Color(1.0, 0.85, 0.2)},
]
const PERIOD_TABS := [
	{"id": "day", "label": "TODAY", "prev": "YESTERDAY"},
	{"id": "week", "label": "WEEK", "prev": "LAST WEEK"},
	{"id": "month", "label": "MONTH", "prev": "LAST MONTH"},
	{"id": "quarter", "label": "SEASON", "prev": "LAST SEASON"},
]
const CACHE_SEC := 30.0
const HeroAccents = preload("res://scripts/PlayerVisual.gd")

var board: String = "endless"
var period: String = "day"
var _vh: float = 854.0
var _top: float = 0.0
var _board_btns: Dictionary = {}
var _period_btns: Dictionary = {}
var _info: Label
var _prev: Label
var _scroll: TouchScroll
var _me_row: Control
var _profile: Label
var _rename_btn: Button
var _status: Label
var _retry_btn: Button
var _req_id: int = 0
var _cache: Dictionary = {}   # "board/period" -> {"t": sn, "data": Dictionary}

static func open(parent: Node, start_board: String = "") -> OnlineBoard:
	var b = OnlineBoard.new()
	if start_board != "":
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
		_open_name_dialog(true)

# ── Yerleşim ────────────────────────────────────────────────────────────────
func _build() -> void:
	var title = _label("🏆 LEADERBOARD", Vector2(0, 12 + _top), Vector2(480, 38), 24, Color(1.0, 0.85, 0.3), 3)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_shadow_color", Color(0.5, 0.3, 0.0, 0.8))
	title.add_theme_constant_override("shadow_outline_size", 8)
	# Profil: ad + rozetler + değiştir
	_profile = _label("", Vector2(20, 54 + _top), Vector2(300, 26), 13, Color(0.85, 0.9, 1.0), 1)
	_profile.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_profile.clip_text = true
	_rename_btn = _pill_button("✏️ RENAME", Vector2(330, 52 + _top), Vector2(130, 30), Color(0.5, 0.85, 1.0), _on_rename)
	_rename_btn.add_theme_font_size_override("font_size", 11)
	# Sıralama sekmeleri
	var x := 14.0
	for t in BOARD_TABS:
		var b = _tab(t["label"], Vector2(x, 88 + _top), Vector2(88, 38), t["col"], func(): _select(t["id"], period))
		b.add_theme_font_size_override("font_size", 10)
		_board_btns[t["id"]] = b
		x += 91.0
	# Dönem sekmeleri
	x = 24.0
	for p in PERIOD_TABS:
		var b = _tab(p["label"], Vector2(x, 132 + _top), Vector2(104, 32), Color(0.85, 0.9, 1.0), func(): _select(board, p["id"]))
		b.add_theme_font_size_override("font_size", 11)
		_period_btns[p["id"]] = b
		x += 110.0
	_info = _label("", Vector2(20, 170 + _top), Vector2(440, 18), 11, Color(0.75, 0.8, 0.95), 1)
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prev = _label("", Vector2(20, 189 + _top), Vector2(440, 18), 10, Color(1.0, 0.8, 0.4, 0.9), 1)
	_prev.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prev.clip_text = true
	_scroll = TouchScroll.new()
	_scroll.position = Vector2(0, 212 + _top)
	_scroll.size = Vector2(480, _vh - 212 - _top - 126)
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
	var online = Online.active and Online.registered()
	var bd = Online.badges()
	var medals = ""
	for pair in [["g", "🥇"], ["s", "🥈"], ["b", "🥉"]]:
		if int(bd.get(pair[0], 0)) > 0:
			medals += "  %s%d" % [pair[1], int(bd[pair[0]])]
	_profile.text = ("👤 " + Online.player_name() + medals) if online else "👤 Offline"
	_rename_btn.visible = online
	_rename_btn.text = "🎬 RENAME" if Online.rename_needs_ad() else "✏️ RENAME"

# ── Sekme seçimi ve veri ────────────────────────────────────────────────────
func _key() -> String:
	return board + "/" + period

func _select(b: String, p: String) -> void:
	board = b
	if board == "daily":
		p = "day"
	period = p
	for id in _board_btns:
		_style_tab(_board_btns[id], id == board, _tab_color(id))
	for id in _period_btns:
		var btn: Button = _period_btns[id]
		btn.visible = board != "runs" and (board != "daily" or id == "day")
		_style_tab(btn, id == period, Color(0.85, 0.9, 1.0))
	_clear_list()
	_info.text = ""
	_prev.text = ""
	_retry_btn.visible = false
	if board == "runs":
		_show_local_runs()
		return
	if not Online.active:
		_show_status("Online leaderboard is unavailable right now.\nYour scores are saved on this phone.", false)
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
	var ends = _fmt_duration(int(d.get("ends_in", 0)))
	_info.text = "⏳ Ends in %s   ·   Top 3 win 💰 %d / %d / %d" % [ends, int(rw[0]), int(rw[1]), int(rw[2])]
	var prev: Array = d.get("prev", [])
	if not prev.is_empty():
		var parts = []
		var medals = ["🥇", "🥈", "🥉"]
		for e in prev:
			parts.append("%s %s" % [medals[clampi(int(e.get("rank", 1)) - 1, 0, 2)], str(e.get("name", ""))])
		var pl = "YESTERDAY"
		for p in PERIOD_TABS:
			if p["id"] == period:
				pl = p["prev"]
		_prev.text = "%s:  %s" % [pl, "   ".join(parts)]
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
		"endless": return "No climbers yet.\nReach a new stage in ♾️ ENDLESS to take #1!"
		"dash": return "No runs yet.\nPlay ⚡ POLARITY DASH from ARCADE to take #1!"
		"vortex": return "No scores yet.\nPlay 🌀 MAGNET VORTEX from ARCADE to take #1!"
		_: return "Nobody has cleared today's challenge yet.\nBe the first in 📅 DAILY!"

func _set_me_row(me) -> void:
	for c in _me_row.get_children():
		c.queue_free()
	if board == "runs":
		return
	if me == null:
		if Online.active and Online.registered():
			var l = _label("You're not on this board yet. Play to join!", Vector2(0, 14), Vector2(440, 22), 12, Color(0.65, 0.7, 0.9), 1)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.reparent(_me_row, false)
		return
	var r = _row(me, Vector2(0, 0), true)
	_me_row.add_child(r)

func _show_status(text: String, retry: bool) -> void:
	_status.text = text
	_retry_btn.visible = retry

func _clear_list() -> void:
	for c in _scroll.content.get_children():
		c.queue_free()
	_scroll.set("_offset", 0.0)

func _show_local_runs() -> void:
	_info.text = "Your best campaign runs on this phone"
	_set_me_row(null)
	var entries = Leaderboard.load_entries()
	if entries.is_empty():
		_show_status("No scores yet!\nPlay the levels to set a record 🎮", false)
		return
	var y := 0.0
	var i := 0
	for e in entries:
		i += 1
		var fake = {"rank": i, "name": "Level %d   ·   %s" % [int(e["level"]), str(e["date"]).substr(5, 5)],
			"value": int(e["score"]), "hero": -1, "badges": {}}
		_scroll.add_content(_row(fake, Vector2(20, y)))
		y += 48.0

# ── Satır ───────────────────────────────────────────────────────────────────
func _row(e: Dictionary, pos: Vector2, pinned: bool = false) -> Control:
	var rank = int(e.get("rank", 0))
	var me = bool(e.get("me", false)) or pinned
	var p = Panel.new()
	p.position = pos
	p.size = Vector2(440, 42)
	var sb = StyleBoxFlat.new()
	var gold = Color(1.0, 0.8, 0.25)
	sb.bg_color = Color(0.1, 0.16, 0.3, 0.98) if me else (Color(0.12, 0.1, 0.03, 0.95) if rank <= 3 else Color(0.06, 0.06, 0.13, 0.9))
	sb.border_color = Color(0.4, 0.85, 1.0, 0.95) if me else (Color(gold.r, gold.g, gold.b, 0.55) if rank <= 3 else Color(0.2, 0.2, 0.3, 0.6))
	sb.set_border_width_all(1)
	sb.border_width_left = 4
	sb.set_corner_radius_all(10)
	p.add_theme_stylebox_override("panel", sb)
	var medals = ["🥇", "🥈", "🥉"]
	var rk = _label(medals[rank - 1] if rank >= 1 and rank <= 3 else "#%d" % rank, Vector2(6, 0), Vector2(48, 42), 18 if rank <= 3 else 13,
		Color(0.8, 0.85, 1.0), 1)
	rk.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rk.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rk.reparent(p, false)
	var hero = int(e.get("hero", -1))
	var nx := 56.0
	if hero >= 0:
		var dot = _label("●", Vector2(54, 0), Vector2(18, 42), 14, HeroAccents.HERO_ACCENTS[clampi(hero, 0, HeroAccents.HERO_ACCENTS.size() - 1)], 0)
		dot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		dot.reparent(p, false)
		nx = 74.0
	var nm = str(e.get("name", ""))
	if pinned:
		nm = "YOU · " + nm
	var name_lbl = _label(nm, Vector2(nx, 0), Vector2(250 - (nx - 56), 42), 13,
		Color(0.55, 0.95, 1.0) if me else Color(0.9, 0.92, 1.0), 1)
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_lbl.clip_text = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.reparent(p, false)
	var bd: Dictionary = e.get("badges", {})
	var bt = ""
	for pair in [["g", "🥇"], ["s", "🥈"], ["b", "🥉"]]:
		if int(bd.get(pair[0], 0)) > 0:
			bt += "%s%d" % [pair[1], int(bd[pair[0]])]
	if bt != "":
		var bl = _label(bt, Vector2(250, 0), Vector2(80, 42), 9, Color(1, 0.9, 0.6), 0)
		bl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		bl.clip_text = true
		bl.reparent(p, false)
	var val = _label(fmt_value(board, int(e.get("value", 0))), Vector2(300, 0), Vector2(130, 42), 14,
		gold if rank <= 3 else Color(0.85, 0.88, 1.0), 2)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	val.reparent(p, false)
	return p

static func fmt_value(b: String, v: int) -> String:
	match b:
		"endless": return "STAGE %d" % v
		"dash": return "%d m" % v
		"vortex": return _thousands(v)
		"daily": return Progress.format_time(v)
		"runs": return "%d 💰" % v
	return str(v)

static func _thousands(v: int) -> String:
	var s = str(abs(v))
	var out = ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if v < 0 else "") + s + out

static func _fmt_duration(sec: int) -> String:
	if sec >= 86400:
		return "%dd %dh" % [sec / 86400, (sec % 86400) / 3600]
	if sec >= 3600:
		return "%dh %dm" % [sec / 3600, (sec % 3600) / 60]
	return "%dm" % max(1, sec / 60)

# ── Ad değiştirme ───────────────────────────────────────────────────────────
func _on_rename() -> void:
	if not Online.rename_needs_ad():
		_open_name_dialog(false)
		return
	_rename_btn.disabled = true
	_rename_btn.text = "⏳ LOADING AD"
	AdManager.show_rewarded_ad(func(earned: bool):
		if not is_instance_valid(self):
			return
		_rename_btn.disabled = false
		if earned:
			Online.grant_rename_credit()
			AnalyticsManager.design_event("Online:RenameAd")
			_open_name_dialog(false)
		_refresh_profile())

func _open_name_dialog(welcome: bool) -> void:
	var d = NameDialog.new()
	d.welcome = welcome
	d.closed.connect(func(changed: bool):
		if changed:
			_cache.clear()
			_select(board, period)
		_refresh_profile())
	add_child(d)

# ── Küçük yardımcılar ───────────────────────────────────────────────────────
func _tab_color(id: String) -> Color:
	for t in BOARD_TABS:
		if t["id"] == id:
			return t["col"]
	return Color.WHITE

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
