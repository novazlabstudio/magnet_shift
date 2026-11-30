class_name HowTo
extends RefCounted

# ARCADE modlarının "HOW TO PLAY" kartı: her kural bir satır (solda canlı çizim, sağda başlık + açıklama).
# Kullanılan yerler: oyun başında (ilk 3 oyunda tam kart, sonra kısa), duraklatma menüsü, ARCADE paneli.
#   HowTo.card(mod)               → Panel (440 genişlik, yükseklik içeriğe göre)
#   HowTo.overlay(ebeveyn, mod)   → karartılmış zemin + kart + GOT IT (kapatınca on_close çağrılır)

const STEPS := {
	"dash": [
		{"art": "dash_flip", "head": "TAP = FLIP POLARITY",
			"text": "Every tap switches you between RED and BLUE. Your color's rail pulls you in: red flies to the TOP rail, blue to the BOTTOM rail."},
		{"art": "dash_block", "head": "DODGE THE SPARK BLOCKS",
			"text": "Yellow blocks are electric. Flip to the other rail before you reach one. A block in the middle? Just stay on either rail."},
		{"art": "dash_gate", "head": "MATCH THE COLOR GATES",
			"text": "A gate only lets you through in ITS color. Flip to match it, then watch out: a block may wait right behind it!"},
		{"art": "dash_coins", "head": "GO FAR · GRAB COINS",
			"text": "You get faster every second. Your score is the distance. Coins go to your wallet. Crashed? Watch an ad once to continue."},
	],
	"vortex": [
		{"art": "vx_drag", "head": "HOLD & DRAG THE MAGNET",
			"text": "Touch and hold to turn the magnet ON. It floats just above your finger and pulls in bolts, nuts, gears and coins."},
		{"art": "vx_vortex", "head": "FEED THE VORTEX",
			"text": "Drag your load onto the glowing VORTEX at the bottom to score it. If you lift your finger, the load drops."},
		{"art": "vx_mult", "head": "BIG LOAD = BIG MULTIPLIER",
			"text": "Every extra piece raises the multiplier, up to x4. Gold bolts are worth 8x. Coins also go to your wallet."},
		{"art": "vx_bomb", "head": "BOMBS STICK TOO!",
			"text": "A stuck bomb lights its fuse. LIFT your finger to throw it away before it blows, or you lose the whole load. Never feed it to the vortex!"},
		{"art": "vx_clock", "head": "60 SECONDS · CLOCKS",
			"text": "You have 60 seconds. Drop a clock into the vortex for +5 seconds. Only delivered scrap counts!"},
	],
}

const ROW_H := 92.0

static func card(mode: String) -> Panel:
	var col: Color = ArcadeKit.COLORS[mode]
	var steps: Array = STEPS[mode]
	var p = Panel.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size = Vector2(440, 62 + steps.size() * ROW_H + 6)
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.04, 0.1, 0.96)
	sb.border_color = Color(col.r, col.g, col.b, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(18)
	sb.shadow_color = Color(col.r, col.g, col.b, 0.3)
	sb.shadow_size = 16
	p.add_theme_stylebox_override("panel", sb)
	var t = _label(Lang.t("%s  HOW TO PLAY") % ArcadeKit.ICONS[mode], Vector2(0, 14), Vector2(440, 30), 19, col.lightened(0.3), 4)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(t)
	var sub = _label(ArcadeKit.TITLES[mode], Vector2(0, 40), Vector2(440, 16), 10, Color(0.65, 0.7, 0.9), 3)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(sub)
	var y = 62.0
	var i = 0
	for st in steps:
		i += 1
		if i > 1:
			var sep = ColorRect.new()
			sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sep.position = Vector2(20, y - 4)
			sep.size = Vector2(400, 1)
			sep.color = Color(1, 1, 1, 0.07)
			p.add_child(sep)
		var art = Node2D.new()
		art.set_script(load("res://scripts/arcade/HowToArt.gd"))
		art.kind = st["art"]
		art.position = Vector2(58, y + 42)
		p.add_child(art)
		var num = _label(str(i), Vector2(14, y + 2), Vector2(20, 20), 11, Color(0.05, 0.05, 0.1), 0)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var nb = StyleBoxFlat.new()
		nb.bg_color = col
		nb.set_corner_radius_all(10)
		num.add_theme_stylebox_override("normal", nb)
		p.add_child(num)
		var h = _label(st["head"], Vector2(110, y + 4), Vector2(316, 20), 13, col.lightened(0.35), 2)
		p.add_child(h)
		var body = Label.new()
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.custom_minimum_size = Vector2(316, 0)
		body.position = Vector2(110, y + 26)
		body.size = Vector2(316, 60)
		body.text = st["text"]
		body.mouse_filter = Control.MOUSE_FILTER_IGNORE
		body.add_theme_font_override("font", UIFont.title(0))
		body.add_theme_font_size_override("font_size", 11)
		body.add_theme_constant_override("line_spacing", 2)
		body.add_theme_color_override("font_color", Color(0.82, 0.86, 0.97))
		p.add_child(body)
		y += ROW_H
	return p

# Tam ekran: karartma + ortada kart + altında GOT IT. on_close isteğe bağlı.
static func overlay(parent: Node, mode: String, on_close: Callable = Callable()) -> Control:
	var col: Color = ArcadeKit.COLORS[mode]
	var vh = parent.get_viewport().get_visible_rect().size.y
	var root = ColorRect.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.color = Color(0, 0, 0.02, 0.88)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(root)
	var c = card(mode)
	var total = c.size.y + 70
	var y0 = max(20.0, (vh - total) * 0.5)
	c.position = Vector2(20, y0)
	root.add_child(c)
	var b = Button.new()
	b.text = "✔  GOT IT"
	b.position = Vector2(120, y0 + c.size.y + 14)
	b.size = Vector2(240, 52)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", UIFont.title(3))
	b.add_theme_font_size_override("font_size", 16)
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(col.r * 0.25, col.g * 0.25, col.b * 0.3, 1)
	sb.border_color = col
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(st, col.lightened(0.3))
	b.pressed.connect(func():
		root.queue_free()
		if on_close.is_valid():
			on_close.call())
	root.add_child(b)
	AnalyticsManager.design_event("Arcade:%s:HowTo" % mode.capitalize())
	return root

static func _label(text: String, pos: Vector2, sz: Vector2, fs: int, col: Color, sp: int) -> Label:
	var l = Label.new()
	l.text = text
	l.position = pos
	l.size = sz
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", UIFont.title(sp))
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	return l
