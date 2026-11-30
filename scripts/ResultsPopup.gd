class_name ResultsPopup
extends ColorRect

# Dönem sonu sonuçları penceresi: oyuncu bir dönem (gün/hafta/ay/sezon) bittikten sonra oyuna ilk girdiğinde
# ana menüde açılır. Katıldığı her sıralamada kaçıncı olduğunu ve kazandığı coin/madalyayı gösterir.
# Coin'ler ödül akışıyla (Online /v1/rewards) cüzdana zaten eklenir; bu pencere bilgi verir.
# Kapatılınca sunucuya "görüldü" bildirilir (Online.ack_results) ve bir daha gösterilmez.

const ScreenUtil = preload("res://scripts/ScreenUtil.gd")
const BOARD := {
	"campaign": {"icon": "🎯", "name": "CAMPAIGN", "col": Color(0.3, 0.85, 1.0)},
	"dash": {"icon": "⚡", "name": "POLARITY DASH", "col": Color(1.0, 0.4, 0.45)},
	"vortex": {"icon": "🌀", "name": "MAGNET VORTEX", "col": Color(0.4, 0.95, 0.85)},
}
const PERIOD_RANK := {"quarter": 0, "month": 1, "week": 2, "day": 3}
const MAX_ROWS := 6

var results: Array = []
var upto: String = ""

static func open(parent: Node, list: Array, upto_key: String) -> ResultsPopup:
	var p = ResultsPopup.new()
	p.results = list
	p.upto = upto_key
	parent.add_child(p)
	return p

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color(0, 0, 0.03, 0.82)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var vh = ScreenUtil.viewport_height(self)
	# madalyalılar önce, sonra büyük dönemler
	results.sort_custom(func(a, b):
		var ma = 0 if str(a.get("medal", "")) != "" else 1
		var mb = 0 if str(b.get("medal", "")) != "" else 1
		if ma != mb:
			return ma < mb
		return int(PERIOD_RANK.get(a.get("period"), 9)) < int(PERIOD_RANK.get(b.get("period"), 9)))
	var rows = results.slice(0, MAX_ROWS)
	var coins = 0
	for r in results:
		coins += int(r.get("coins", 0))
	var ch = 150.0 + rows.size() * 62.0 + 110.0
	var y0 = max(40.0, (vh - ch) * 0.5)
	var card = Panel.new()
	card.position = Vector2(24, y0)
	card.size = Vector2(432, ch)
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.04, 0.1, 0.98)
	sb.border_color = Color(1.0, 0.8, 0.3, 0.9)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(18)
	sb.shadow_color = Color(1.0, 0.7, 0.2, 0.3)
	sb.shadow_size = 20
	card.add_theme_stylebox_override("panel", sb)
	add_child(card)
	_lbl(card, "🏆", Vector2(0, 12), Vector2(432, 44), 34, Color(1, 1, 1), 0, true)
	_lbl(card, "LEADERBOARD RESULTS", Vector2(0, 58), Vector2(432, 28), 19, Color(1.0, 0.85, 0.3), 3, true)
	_lbl(card, "Your final ranks · coins are in your wallet" if coins > 0 else "Finish in the top 3 to win coins & medals!",
		Vector2(0, 88), Vector2(432, 18), 11, Color(0.75, 0.8, 0.95), 1, true)
	var y = 118.0
	var i = 0
	for r in rows:
		_row(card, r, y, i)
		y += 62.0
		i += 1
	if results.size() > MAX_ROWS:
		_lbl(card, Lang.t("+%d more") % (results.size() - MAX_ROWS), Vector2(0, y - 6), Vector2(432, 16), 10, Color(0.6, 0.65, 0.85), 1, true)
	# toplam coin
	var total = _lbl(card, (Lang.t("💰 +%d COINS") % coins) if coins > 0 else "Play today to climb the new boards!", Vector2(0, y + 6), Vector2(432, 34),
		24 if coins > 0 else 13, Color(1.0, 0.85, 0.3) if coins > 0 else Color(0.8, 0.85, 1.0), 2, true)
	if coins > 0:
		var cnt = {"v": 0.0}
		var tw = create_tween()
		tw.tween_interval(0.35)
		tw.tween_method(func(v: float):
			cnt["v"] = v
			total.text = Lang.t("💰 +%d COINS") % int(round(v)), 0.0, float(coins), 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		SoundManager.play_sfx("trophy", -3.0)
	# butonlar
	var first_board = str(rows[0].get("board", "campaign")) if not rows.is_empty() else "campaign"
	_btn(card, "🏆 VIEW BOARD", Vector2(24, y + 52), Vector2(184, 48), Color(1.0, 0.8, 0.3), func():
		_close()
		OnlineBoard.open(get_parent(), first_board))
	_btn(card, Lang.t("✔ AWESOME!") if coins > 0 else "✔ OK", Vector2(224, y + 52), Vector2(184, 48), Color(0.4, 1.0, 0.6), _close)
	card.pivot_offset = card.size * 0.5
	card.scale = Vector2(0.85, 0.85)
	card.modulate.a = 0.0
	var t2 = card.create_tween().set_parallel()
	t2.tween_property(card, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t2.tween_property(card, "modulate:a", 1.0, 0.2)
	AnalyticsManager.design_event("Online:Results:Shown", float(coins))

func _row(card: Control, r: Dictionary, y: float, idx: int) -> void:
	var b = BOARD.get(str(r.get("board")), BOARD["campaign"])
	var col: Color = b["col"]
	var medal = str(r.get("medal", ""))
	var p = Panel.new()
	p.position = Vector2(18, y)
	p.size = Vector2(396, 54)
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.1, 0.03, 0.95) if medal != "" else Color(0.06, 0.06, 0.13, 0.95)
	sb.border_color = Color(1.0, 0.8, 0.25, 0.6) if medal != "" else Color(col.r, col.g, col.b, 0.35)
	sb.set_border_width_all(1)
	sb.border_width_left = 4
	sb.set_corner_radius_all(10)
	p.add_theme_stylebox_override("panel", sb)
	card.add_child(p)
	_lbl(p, "%s %s" % [b["icon"], b["name"]], Vector2(12, 6), Vector2(220, 20), 13, col.lightened(0.25), 1, false)
	_lbl(p, "%s  ·  %s" % [_period_label(str(r.get("period")), str(r.get("key"))), OnlineBoard.fmt_value(str(r.get("board")), int(r.get("value", 0)))],
		Vector2(12, 28), Vector2(240, 18), 10, Color(0.7, 0.75, 0.92), 1, false)
	var medals = {"gold": "🥇", "silver": "🥈", "bronze": "🥉"}
	var rank_txt = ("%s " % medals[medal] if medal != "" else "") + "#%d" % int(r.get("rank", 0))
	_lbl(p, rank_txt, Vector2(230, 4), Vector2(156, 26), 18, Color(1.0, 0.85, 0.3) if medal != "" else Color(1, 1, 1), 1, false).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var c = int(r.get("coins", 0))
	_lbl(p, ("+%d 💰" % c) if c > 0 else Lang.t("of %d players") % int(r.get("total", 0)), Vector2(230, 30), Vector2(156, 18), 11,
		Color(1.0, 0.85, 0.3) if c > 0 else Color(0.6, 0.65, 0.85), 1, false).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	p.modulate.a = 0.0
	p.create_tween().tween_property(p, "modulate:a", 1.0, 0.25).set_delay(0.15 + idx * 0.08)

# Dönem adı: gün için DÜN / tarih, diğerleri "geçen ..." (sunucu günleri Türkiye saatiyle)
func _period_label(period: String, key: String) -> String:
	match period:
		"day":
			var now = int(Time.get_unix_time_from_system()) + 3 * 3600
			if key == Time.get_date_string_from_unix_time(now - 86400):
				return Lang.t("YESTERDAY")
			var parts = key.split("-")
			var months = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]
			if parts.size() == 3:
				return "%s %d" % [Lang.t(months[clampi(int(parts[1]) - 1, 0, 11)]), int(parts[2])]
			return Lang.t("DAY")
		"week": return Lang.t("LAST WEEK")
		"month": return Lang.t("LAST MONTH")
		_: return Lang.t("LAST SEASON")

func _close() -> void:
	Online.ack_results(upto)
	queue_free()

func _lbl(parent: Control, text: String, pos: Vector2, sz: Vector2, fs: int, col: Color, sp: int, center: bool) -> Label:
	var l = Label.new()
	l.text = text
	l.position = pos
	l.size = sz
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.clip_text = true
	if center:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", UIFont.title(sp))
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	parent.add_child(l)
	return l

func _btn(parent: Control, text: String, pos: Vector2, sz: Vector2, col: Color, cb: Callable) -> Button:
	var b = Button.new()
	b.text = text
	b.position = pos
	b.size = sz
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", UIFont.title(2))
	b.add_theme_font_size_override("font_size", 14)
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(col.r * 0.2, col.g * 0.2, col.b * 0.25, 1)
	sb.border_color = Color(col.r, col.g, col.b, 0.9)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(st, col.lightened(0.25))
	b.pressed.connect(cb)
	parent.add_child(b)
	return b
