class_name BombArt
extends RefCounted

# Magnet Vortex bombası (oyunda ve "nasıl oynanır" kartında aynı çizim).
# Klasik çizgi film bombası: parlak, gölgeli koyu küre + metal başlık + kıvrık fitil.
#   lit=false: fitil sönük, gövdede yavaş kırmızı tehlike ışığı (metal parçalardan ayırt edilsin)
#   lit=true : fitil yanar (kısalır, kıvılcım saçar), çevresinde geri sayım halkası; son anda gövde beyaz yanıp söner
# c.draw_* çağrıları çizen düğümün _draw() içinden yapılmalı.

const BODY_R := 14.0

static func draw(c: CanvasItem, p: Vector2, s: float, lit: bool, frac: float, t: float, wobble: float = 0.0) -> void:
	# frac: kalan fitil oranı (1 = yeni yandı, 0 = patlıyor)
	var r = BODY_R * s
	var urgent = lit and frac < 0.3
	var blink = urgent and int(t * 16.0) % 2 == 0
	# zemin gölgesi
	_ellipse(c, p + Vector2(2.5, r * 0.95) * 1.0, r * 0.95, r * 0.32, Color(0, 0, 0, 0.35))
	# tehlike ışığı
	var glow_a = (0.18 + 0.12 * sin(t * 3.0)) if not lit else (0.3 + 0.25 * sin(t * (10.0 + (1.0 - frac) * 24.0)))
	c.draw_circle(p, r * 1.75, Color(1.0, 0.18, 0.1, glow_a * 0.35))
	c.draw_circle(p, r * 1.35, Color(1.0, 0.25, 0.1, glow_a * 0.45))
	# gövde: koyu küre, sol üstten aydınlık (iç içe dairelerle yumuşak geçiş)
	var base = Color(0.07, 0.08, 0.11)
	if blink:
		base = Color(0.95, 0.95, 1.0)
	c.draw_circle(p, r, base)
	for i in 5:
		var k = (i + 1) / 6.0
		var off = Vector2(-0.28, -0.32) * r * k
		c.draw_circle(p + off, r * (1.0 - k * 0.78), Color(0.22, 0.25, 0.33, 0.22) if not blink else Color(1, 1, 1, 0.2))
	# alt sağda mavi kenar ışığı (metal hissi)
	c.draw_arc(p, r - 1.2 * s, 0.15, PI * 0.85, 18, Color(0.45, 0.6, 0.95, 0.45), 1.8 * s)
	# kırmızı tehlike şeridi ve ortada küçük uyarı işareti
	c.draw_arc(p, r * 0.82, PI * 0.92, PI * 2.08, 22, Color(0.85, 0.12, 0.1, 0.9), 2.4 * s)
	_tri(c, p + Vector2(0, r * 0.12), r * 0.42, Color(1.0, 0.78, 0.1))
	c.draw_line(p + Vector2(0, -r * 0.08), p + Vector2(0, r * 0.14), Color(0.1, 0.08, 0.05), 1.6 * s)
	c.draw_circle(p + Vector2(0, r * 0.24), 0.9 * s, Color(0.1, 0.08, 0.05))
	# parlama
	_ellipse(c, p + Vector2(-r * 0.38, -r * 0.42), r * 0.28, r * 0.18, Color(1, 1, 1, 0.55))
	c.draw_circle(p + Vector2(-r * 0.15, -r * 0.58), 1.4 * s, Color(1, 1, 1, 0.7))
	# metal başlık (sağ üste eğik)
	var dir = Vector2(0.55, -0.83).rotated(wobble * 0.15)
	var cap_c = p + dir * r * 0.98
	var side = dir.orthogonal()
	var w = 5.2 * s
	var h = 4.6 * s
	var pts = PackedVector2Array([cap_c - side * w - dir * h * 0.3, cap_c + side * w - dir * h * 0.3,
		cap_c + side * w * 0.85 + dir * h, cap_c - side * w * 0.85 + dir * h])
	c.draw_colored_polygon(pts, Color(0.55, 0.58, 0.66))
	c.draw_line(pts[0], pts[1], Color(0.85, 0.88, 0.95), 1.4 * s)
	c.draw_line(pts[3], pts[2], Color(0.3, 0.32, 0.38), 1.4 * s)
	# fitil: başlıktan kıvrılarak çıkan ip; yandıkça kısalır
	var start = cap_c + dir * h
	var length = 15.0 * s * (frac if lit else 1.0) + 2.0 * s
	var fuse = PackedVector2Array()
	var n = 8
	for i in n + 1:
		var f = i / float(n)
		var q = start + dir * length * f + side * sin(f * PI * 1.4 + wobble) * 4.0 * s * f
		fuse.append(q)
	c.draw_polyline(fuse, Color(0.42, 0.3, 0.18), 3.0 * s)
	c.draw_polyline(fuse, Color(0.8, 0.65, 0.42), 1.4 * s)
	var tip = fuse[fuse.size() - 1]
	if lit:
		# kıvılcım: dönen ışınlar + parlak çekirdek
		c.draw_circle(tip, 6.0 * s, Color(1.0, 0.55, 0.1, 0.35))
		for k in 6:
			var a = t * 9.0 + k * TAU / 6.0
			var ln = (5.0 + 3.0 * sin(t * 30.0 + k)) * s
			c.draw_line(tip, tip + Vector2(cos(a), sin(a)) * ln, Color(1.0, 0.9, 0.35, 0.9), 1.4 * s)
		c.draw_circle(tip, 2.4 * s, Color(1, 1, 0.85))
		# geri sayım halkası
		var col = Color(1.0, 0.85, 0.2).lerp(Color(1.0, 0.15, 0.1), 1.0 - frac)
		c.draw_arc(p, r * 1.55, -PI / 2.0, -PI / 2.0 + TAU * frac, 32, col, 3.0 * s)
		c.draw_arc(p, r * 1.55, -PI / 2.0 + TAU * frac, -PI / 2.0 + TAU, 32, Color(col.r, col.g, col.b, 0.18), 3.0 * s)
	else:
		c.draw_circle(tip, 1.8 * s, Color(0.3, 0.25, 0.2))

static func _ellipse(c: CanvasItem, ctr: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts = PackedVector2Array()
	for i in 18:
		var a = i * TAU / 18.0
		pts.append(ctr + Vector2(cos(a) * rx, sin(a) * ry))
	c.draw_colored_polygon(pts, col)

static func _tri(c: CanvasItem, ctr: Vector2, s: float, col: Color) -> void:
	c.draw_colored_polygon(PackedVector2Array([ctr + Vector2(0, -s), ctr + Vector2(s * 0.95, s * 0.7), ctr + Vector2(-s * 0.95, s * 0.7)]), col)
