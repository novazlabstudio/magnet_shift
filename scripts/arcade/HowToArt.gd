extends Node2D

# "Nasıl oynanır" kartındaki küçük canlı çizimler (80x80, merkez 0,0). kind: hangi kural anlatılıyor.

var kind: String = "dash_flip"
var _t: float = 0.0

const RED := Color(1.0, 0.27, 0.33)
const BLUE := Color(0.25, 0.62, 1.0)
const SPARK := Color(1.0, 0.92, 0.45)
const CYAN := Color(0.35, 0.88, 1.0)

func _process(delta: float) -> void:
	_t += delta
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(-40, -40, 80, 80), Color(0.02, 0.03, 0.07))
	match kind:
		"dash_flip": _dash_flip()
		"dash_block": _dash_block()
		"dash_gate": _dash_gate()
		"dash_coins": _dash_coins()
		"vx_drag": _vx_drag()
		"vx_vortex": _vx_vortex()
		"vx_mult": _vx_mult()
		"vx_bomb": _vx_bomb()
		"vx_clock": _vx_clock()
	draw_rect(Rect2(-40, -40, 80, 80), Color(1, 1, 1, 0.14), false, 1.0)

# ── ortak parçalar ─────────────────────────────────────────────────────────
func _rails() -> void:
	draw_rect(Rect2(-40, -36, 80, 6), Color(RED.r * 0.55, RED.g * 0.55, RED.b * 0.55))
	draw_rect(Rect2(-40, -30, 80, 1.5), RED)
	draw_rect(Rect2(-40, 30, 80, 6), Color(BLUE.r * 0.55, BLUE.g * 0.55, BLUE.b * 0.55))
	draw_rect(Rect2(-40, 28.5, 80, 1.5), BLUE)

func _hero(p: Vector2, col: Color) -> void:
	draw_circle(p, 9, Color(col.r, col.g, col.b, 0.25))
	draw_circle(p, 5.5, Color(0.9, 0.95, 1.0))
	draw_arc(p, 8, 0, TAU, 20, col, 2.0)

func _finger(p: Vector2, down: bool) -> void:
	var c = Color(1, 1, 1, 0.9)
	if down:
		draw_arc(p, 9 + fmod(_t * 20.0, 6.0), 0, TAU, 18, Color(1, 1, 1, 0.5), 1.5)
	draw_circle(p, 5.5, c)
	draw_rect(Rect2(p.x - 5.5, p.y, 11, 14), c)

func _ease(x: float) -> float:
	x = clamp(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)

func _block(r: Rect2) -> void:
	draw_rect(r, Color(0.17, 0.15, 0.22))
	draw_rect(r, SPARK, false, 1.5)
	var rng = RandomNumberGenerator.new()
	rng.seed = int(_t * 14.0)
	var pts = PackedVector2Array()
	for j in 4:
		pts.append(Vector2(r.position.x + rng.randf_range(-3, 3), r.position.y + 4 + j * (r.size.y - 8) / 3.0))
	draw_polyline(pts, Color(1, 1, 0.85, 0.9), 1.2)

func _magnet(p: Vector2, on: bool) -> void:
	if on:
		for k in 2:
			var f = fmod(_t * 1.5 + k * 0.5, 1.0)
			draw_arc(p, 26.0 * (1.0 - f) + 6, 0, TAU, 24, Color(CYAN.r, CYAN.g, CYAN.b, 0.35 * f), 1.5)
	draw_arc(p, 7, PI * 0.05, PI * 0.95, 12, Color(0.75, 0.8, 0.9), 4.0)
	draw_rect(Rect2(p.x - 9, p.y - 3, 4, 5), Color(1.0, 0.3, 0.3))
	draw_rect(Rect2(p.x + 5, p.y - 3, 4, 5), Color(0.3, 0.6, 1.0))

func _nut(p: Vector2, r: float = 3.5) -> void:
	draw_circle(p, r, Color(0.72, 0.76, 0.82))
	draw_circle(p, r * 0.4, Color(0.05, 0.07, 0.11))

func _swirl(c: Vector2, r: float) -> void:
	for arm in 4:
		var pts = PackedVector2Array()
		for i in 10:
			var f = i / 9.0
			var a = _t * 2.4 + arm * TAU / 4.0 + f * 3.0
			pts.append(c + Vector2(cos(a), sin(a)) * r * (1.0 - f * 0.9))
		draw_polyline(pts, Color(CYAN.r, CYAN.g, CYAN.b, 0.6), 1.6)
	draw_arc(c, r, 0, TAU, 28, Color(CYAN.r, CYAN.g, CYAN.b, 0.85), 1.6)

# ── Polarity Dash ──────────────────────────────────────────────────────────
func _dash_flip() -> void:
	_rails()
	var ph = fmod(_t, 2.0)
	var up = ph < 1.0
	var k = _ease(fmod(_t, 1.0) / 0.3)
	var y = lerp(18.0, -18.0, k) if up else lerp(-18.0, 18.0, k)
	var col = RED if up else BLUE
	_hero(Vector2(-6, y), col)
	if fmod(_t, 1.0) < 0.25:
		_finger(Vector2(22, 8), true)
	var tc = RED if up else BLUE
	draw_line(Vector2(-6, y), Vector2(-6, -27 if up else 27), Color(tc.r, tc.g, tc.b, 0.35), 2.0)

func _dash_block() -> void:
	_rails()
	var x = 40.0 - fmod(_t * 40.0, 100.0)
	_block(Rect2(x, -28, 12, 30))
	var near = x < 14 and x > -26
	var y = 18.0 if near or x < -26 else -18.0
	if x > 14 and x < 30:
		y = lerp(-18.0, 18.0, _ease((30 - x) / 16.0))
	_hero(Vector2(-18, y), BLUE if y > 0 else RED)

func _dash_gate() -> void:
	_rails()
	var x = 40.0 - fmod(_t * 36.0, 100.0)
	var gr = Rect2(x, -28, 8, 56)
	draw_rect(gr, Color(RED.r, RED.g, RED.b, 0.45))
	draw_line(Vector2(x, -28), Vector2(x, 28), RED, 1.5)
	draw_line(Vector2(x + 8, -28), Vector2(x + 8, 28), RED, 1.5)
	draw_circle(Vector2(x + 4, 0), 5, Color(0.05, 0.05, 0.1))
	draw_arc(Vector2(x + 4, 0), 5, 0, TAU, 14, RED, 1.5)
	# kahraman kapıdan önce kırmızıya geçer
	var red_now = x < 22 and x > -30
	var y = -18.0 if red_now else 18.0
	_hero(Vector2(-18, y), RED if red_now else BLUE)
	if x < 14 and x > -26:
		draw_string(ThemeDB.fallback_font, Vector2(-36, 38), Lang.t("MATCH!"), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.5, 1.0, 0.6))

func _dash_coins() -> void:
	_rails()
	var off = fmod(_t * 50.0, 24.0)
	for i in 5:
		var x = 40 - off - i * 24 + 24
		if x < -12:
			continue
		draw_circle(Vector2(x, 18), 4.5, Color(1.0, 0.75, 0.0))
		draw_circle(Vector2(x, 18), 3.0, Color(1.0, 0.88, 0.3))
	for i in 4:
		draw_circle(Vector2(-26 - i * 4, 18), 3.2 - i * 0.6, Color(BLUE.r, BLUE.g, BLUE.b, 0.4))
	_hero(Vector2(-22, 18), BLUE)
	draw_string(ThemeDB.fallback_font, Vector2(-30, -10), "%d m" % int(_t * 9.0 + 120), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1))

# ── Magnet Vortex ──────────────────────────────────────────────────────────
func _vx_drag() -> void:
	var f = Vector2(sin(_t * 1.1) * 16.0, 22 + cos(_t * 0.8) * 4.0)
	var m = f + Vector2(0, -26)
	_magnet(m, true)
	for i in 4:
		var a = _t * 1.8 + i * TAU / 4.0
		_nut(m + Vector2(cos(a), sin(a)) * 12.0)
	_nut(Vector2(-28, -28))
	_nut(Vector2(28, -24))
	_finger(f, true)

func _vx_vortex() -> void:
	var c = Vector2(0, 18)
	_swirl(c, 18)
	var ph = fmod(_t, 2.2) / 2.2
	var m = Vector2(lerp(-20.0, 0.0, _ease(ph * 1.6)), lerp(-26.0, 6.0, _ease(ph * 1.6)))
	_magnet(m, true)
	var k = clamp((ph - 0.62) / 0.3, 0.0, 1.0)
	for i in 4:
		var a = _t * 1.8 + i * TAU / 4.0
		var p = m + Vector2(cos(a), sin(a)) * 12.0
		if k > 0:
			p = p.lerp(c, k)
		if k < 1.0:
			_nut(p, 3.5 * (1.0 - k * 0.7))
	if k >= 1.0:
		draw_string(ThemeDB.fallback_font, Vector2(-14, -22), "+120", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.9, 0.4))

func _vx_mult() -> void:
	var m = Vector2(0, -2)
	var n = 3 + int(fmod(_t * 2.0, 10.0))
	_magnet(m, true)
	for i in n:
		var a = _t * 1.5 + i * TAU / n
		var rr = 12.0 + (i % 3) * 5.0
		if i % 5 == 4:
			draw_circle(m + Vector2(cos(a), sin(a)) * rr, 3.5, Color(1.0, 0.8, 0.1))
		else:
			_nut(m + Vector2(cos(a), sin(a)) * rr, 3.0)
	var mult = min(1.0 + 0.12 * (n - 1), 4.0)
	draw_string(ThemeDB.fallback_font, Vector2(-16, 36), "x%.1f" % mult, HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
		Color(1.0, 0.9, 0.4) if mult < 2.0 else Color(1.0, 0.55, 1.0))

func _vx_bomb() -> void:
	# bomba mıknatısa yapışır → fitil yanar → parmak kalkar → bomba fırlar → uzakta patlar
	var cyc = fmod(_t, 3.0)
	var m = Vector2(-8, -6)
	var held = cyc < 1.4
	_magnet(m, held)
	var p: Vector2
	if held:
		p = m + Vector2(14, 10)
	else:
		var k = clamp((cyc - 1.4) / 0.7, 0.0, 1.0)
		p = (m + Vector2(14, 10)).lerp(Vector2(26, 26), _ease(k))
	if cyc < 2.3:
		var frac = clamp(1.0 - cyc / 2.3, 0.0, 1.0)
		BombArt.draw(self, p, 0.6, cyc > 0.25, frac if cyc > 0.25 else 1.0, _t)
	else:
		var f = (cyc - 2.3) / 0.7
		draw_circle(Vector2(26, 26), 6 + f * 18, Color(1.0, 0.6, 0.15, 0.7 * (1.0 - f)))
		draw_arc(Vector2(26, 26), 8 + f * 22, 0, TAU, 20, Color(1.0, 0.8, 0.3, 0.8 * (1.0 - f)), 2.0)
	if cyc > 1.2 and cyc < 1.9:
		draw_string(ThemeDB.fallback_font, Vector2(-36, 34), Lang.t("LET GO!"), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.5, 0.4))
	_finger(m + Vector2(0, 26), held)

func _vx_clock() -> void:
	var c = Vector2(0, -4)
	draw_circle(c, 15, Color(0.3, 0.95, 0.9))
	draw_circle(c, 12, Color(0.92, 1.0, 1.0))
	draw_line(c, c + Vector2(0, -8).rotated(_t * 2.0), Color(0.1, 0.2, 0.25), 2.0)
	draw_line(c, c + Vector2(5, 0).rotated(_t * 0.3), Color(0.1, 0.2, 0.25), 2.0)
	draw_rect(Rect2(c.x - 3, c.y - 20, 6, 4), Color(0.3, 0.95, 0.9))
	var a = 0.5 + 0.5 * sin(_t * 4.0)
	draw_string(ThemeDB.fallback_font, Vector2(-16, 32), Lang.t("+5 s"), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.5, 1.0, 0.9, 0.5 + a * 0.5))
