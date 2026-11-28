extends Node2D

# ARCADE panelindeki mod kartlarının küçük canlı önizlemesi (120x120, merkez 0,0).

var mode: String = "dash"
var _t: float = 0.0

func _process(delta: float) -> void:
	_t += delta
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(-60, -60, 120, 120), Color(0.02, 0.03, 0.07))
	if mode == "dash":
		_dash()
	else:
		_vortex()
	draw_rect(Rect2(-60, -60, 120, 120), Color(1, 1, 1, 0.15), false, 1.0)

func _dash() -> void:
	var red = Color(1.0, 0.27, 0.33)
	var blue = Color(0.25, 0.62, 1.0)
	draw_rect(Rect2(-60, -46, 120, 8), Color(red.r * 0.5, red.g * 0.5, red.b * 0.5))
	draw_rect(Rect2(-60, 38, 120, 8), Color(blue.r * 0.5, blue.g * 0.5, blue.b * 0.5))
	draw_rect(Rect2(-60, -39, 120, 1.5), red)
	draw_rect(Rect2(-60, 37.5, 120, 1.5), blue)
	# kayan bloklar ve kapı
	var off = fmod(_t * 70.0, 120.0)
	for k in 2:
		var x = 60 - off - k * 60
		if x < -70:
			x += 120
		var top = k == 0
		draw_rect(Rect2(x, -38 if top else 0, 12, 38), Color(0.2, 0.18, 0.25))
		draw_rect(Rect2(x, -38 if top else 0, 12, 38), Color(1.0, 0.9, 0.45, 0.8), false, 1.5)
	# kahraman: her 0.9 sn'de bir ray değiştirir
	var phase = fmod(_t, 1.8)
	var up = phase < 0.9
	var k2 = clamp(fmod(_t, 0.9) / 0.25, 0.0, 1.0)
	var y_from = 26.0 if up else -26.0
	var y_to = -26.0 if up else 26.0
	var y = lerp(y_from, y_to, k2 * k2 * (3 - 2 * k2))
	var c = red if up else blue
	for i in 5:
		draw_circle(Vector2(-34 - i * 5, y), 4.0 - i * 0.6, Color(c.r, c.g, c.b, 0.4 - i * 0.07))
	draw_circle(Vector2(-30, y), 9, Color(c.r, c.g, c.b, 0.25))
	draw_circle(Vector2(-30, y), 6, Color(0.9, 0.95, 1.0))
	draw_arc(Vector2(-30, y), 9, 0, TAU, 20, c, 2.0)

func _vortex() -> void:
	var c = Vector2(0, 26)
	for arm in 4:
		var pts = PackedVector2Array()
		for i in 12:
			var f = i / 11.0
			var a = _t * 2.4 + arm * TAU / 4.0 + f * 3.0
			pts.append(c + Vector2(cos(a), sin(a)) * 26.0 * (1.0 - f * 0.9))
		draw_polyline(pts, Color(0.35, 0.85, 1.0, 0.6), 2.0)
	draw_arc(c, 26, 0, TAU, 32, Color(0.4, 0.9, 1.0, 0.8), 2.0)
	# mıknatıs ve etrafında dönen hurda
	var m = Vector2(sin(_t * 1.3) * 22.0, -24 + cos(_t * 0.9) * 6.0)
	for i in 6:
		var a = _t * 1.6 + i * TAU / 6.0
		var p = m + Vector2(cos(a), sin(a)) * 17.0
		if i % 3 == 0:
			draw_circle(p, 4.0, Color(1.0, 0.8, 0.1))
		else:
			draw_circle(p, 3.6, Color(0.72, 0.76, 0.82))
			draw_circle(p, 1.4, Color(0.1, 0.1, 0.15))
	draw_arc(m, 9, PI * 0.05, PI * 0.95, 12, Color(0.75, 0.8, 0.9), 5.0)
	draw_rect(Rect2(m.x - 11, m.y - 2, 5, 6), Color(1.0, 0.3, 0.3))
	draw_rect(Rect2(m.x + 6, m.y - 2, 5, 6), Color(0.3, 0.6, 1.0))
