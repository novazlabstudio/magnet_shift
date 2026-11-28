extends Node2D

# ⚡ POLARITY DASH — ARCADE yan modu (kampanyadan tamamen ayrı, yatay sonsuz koşu).
# Kahraman sağa doğru kendiliğinden uçar. Üst ray KIRMIZI, alt ray MAVİ mıknatıstır.
# Dokunuş kutbu değiştirir: kahraman kendi renginin rayına çekilir (yer çekimi gibi takla atar).
#   - Kıvılcımlı bloklar (raylara bağlı ya da ortada): değersen biter.
#   - Renk kapıları (tam yükseklik): yalnızca AYNI renkteyken geçilir.
#   - Coin'ler cüzdana gider. Skor = metre. Hız zamanla artar (en çok 16,5 m/sn; sunucu sınırı 18).
# Bir kez reklamla devam. Tüm çizim tek düğümde (_draw), fizik motoru yok: ekran koordinatı = dünya x - mesafe + HERO_X.

const HERO_X := 118.0
const R := 14.0               # kahramanın çarpışma yarıçapı (görselden küçük: affedici)
const ACC := 3300.0           # mıknatıs çekimi (px/sn²)
const VMAX := 1150.0
const PX_PER_M := 40.0
const SPEED0 := 330.0
const SPEED_MAX := 660.0
const SPEED_UP := 6.5         # px/sn her saniye
const CORRIDOR := 330.0       # raylar arası iç yükseklik
const RED := Color(1.0, 0.27, 0.33)
const BLUE := Color(0.25, 0.62, 1.0)
const SPARK := Color(1.0, 0.92, 0.45)

var vh := 854.0
var cy := 0.0
var top_y := 0.0
var bot_y := 0.0
var lane_top := 0.0
var lane_bot := 0.0

var dist := 0.0
var speed := SPEED0
var t := 0.0
var pol := -1                 # -1 mavi (alt), +1 kırmızı (üst)
var hy := 0.0
var vy := 0.0
var started := false
var alive := true
var over := false
var continued := false
var invuln := 0.0
var coins := 0
var gates := 0
var shake := 0.0
var obstacles: Array = []     # {kind: spike|float|gate, x, w, y0, y1, c, done}
var coin_list: Array = []     # {x, y, got}
var parts: Array = []         # {p, v, life, max, col, r}
var stars: Array = []
var next_x := 900.0
var best := 0
var best_announced := false
var hero_holder: Node2D
var hero: Node2D
var scroller: Node2D
var hud: ArcadeHUD

func _ready() -> void:
	vh = get_viewport().get_visible_rect().size.y
	cy = vh * 0.53
	top_y = cy - CORRIDOR * 0.5
	bot_y = cy + CORRIDOR * 0.5
	lane_top = top_y + R + 5.0
	lane_bot = bot_y - R - 5.0
	hy = lane_bot
	best = Progress.arcade_best("dash")
	for i in 70:
		stars.append({"x": randf() * 480.0, "y": randf() * vh, "d": randf_range(0.08, 0.45), "s": randf_range(0.6, 2.0)})
	scroller = Node2D.new()
	add_child(scroller)
	var trail_id = Progress.current_trail()
	hero_holder = Node2D.new()
	hero_holder.position = Vector2(HERO_X, hy)
	add_child(hero_holder)
	_spawn_hero()
	if trail_id != "none":
		var tr = Node2D.new()
		tr.set_script(load("res://scripts/TrailFX.gd"))
		scroller.add_child(tr)
		tr.setup(hero_holder, trail_id)
	hud = ArcadeHUD.new().setup("dash")
	add_child(hud)
	hud.set_main("0 m")
	hud.set_sub("BEST %d m" % best if best > 0 else "POLARITY DASH")
	hud.set_right("💰 0")
	hud.show_intro("⚡ POLARITY DASH", [
		"TAP to flip your polarity  🔴 ↔ 🔵",
		"Your color's rail pulls you in",
		"Pass gates only in THEIR color",
		"Dodge the sparks · grab the coins",
	], "TAP TO START")
	AnalyticsManager.design_event("Arcade:Dash:Open")

func _spawn_hero() -> void:
	if hero:
		hero.queue_free()
	hero = Node2D.new()
	hero.set_script(load("res://scripts/PlayerVisual.gd"))
	hero.scale = Vector2(0.9, 0.9)
	hero_holder.add_child(hero)

# ── Girdi ──────────────────────────────────────────────────────────────────
func _unhandled_input(event: InputEvent) -> void:
	var pressed = false
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pressed = true
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		pressed = true
	if not pressed or over or get_tree().paused:
		return
	get_viewport().set_input_as_handled()
	if not started:
		started = true
		hud.hide_intro()
		return
	if alive:
		flip()

func flip() -> void:
	pol = -pol
	vy *= 0.25
	SoundManager.play_sfx("flip", -8.0, 1.15 if pol > 0 else 0.9)
	var c = _pcol()
	for i in 6:
		_part(Vector2(HERO_X, hy), Vector2(randf_range(-160, 40), randf_range(-120, 120)), c, 0.35, 2.5)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED and started and alive and not over and hud and not hud.is_paused():
		hud.toggle_pause()

# ── Döngü ──────────────────────────────────────────────────────────────────
func _process(delta: float) -> void:
	delta = min(delta, 0.05)
	_update_parts(delta)
	shake = max(0.0, shake - delta * 2.5)
	if started and alive:
		t += delta
		speed = min(SPEED0 + t * SPEED_UP, SPEED_MAX)
		dist += speed * delta
		invuln = max(0.0, invuln - delta)
		_move_hero(delta)
		_generate()
		_collide()
		var m = int(dist / PX_PER_M)
		hud.set_main("%d m" % m)
		if best > 0 and not best_announced and m > best:
			best_announced = true
			hud.float_text("⭐ NEW BEST!", Vector2(240, cy - 40), Color(1.0, 0.85, 0.3), 22)
			SoundManager.play_sfx("trophy", -6.0)
	elif not started:
		# başlamadan önce: kahraman alt rayda hafifçe süzülür
		hero_holder.position.y = lane_bot + sin(Time.get_ticks_msec() / 300.0) * 2.0
	# İz (TrailFX) kaydırıcının içinde: noktalar dünya x'inde kalır, kaydırıcı sola kaydıkça iz geride akar
	scroller.position.x = -dist
	position = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake * 10.0
	queue_redraw()

func _move_hero(delta: float) -> void:
	var target = lane_top if pol > 0 else lane_bot
	var dir = sign(target - hy)
	if abs(target - hy) < 0.5:
		hy = target
		vy = 0.0
	else:
		vy = clamp(vy + dir * ACC * delta, -VMAX, VMAX)
		hy += vy * delta
		if (dir > 0 and hy >= target) or (dir < 0 and hy <= target):
			hy = target
			if abs(vy) > 500:
				shake = max(shake, 0.12)
				for i in 5:
					_part(Vector2(HERO_X, hy + (-R if pol > 0 else R)), Vector2(randf_range(-180, 40), randf_range(-60, 60)), _pcol(), 0.3, 2.0)
			vy = 0.0
	hero_holder.position.y = hy
	# kendi rayına "ayaklarıyla" bassın: üstteyken baş aşağı
	var want = -1.0 if pol > 0 else 1.0
	hero_holder.scale.y = move_toward(hero_holder.scale.y, want, delta * 9.0)
	if abs(hero_holder.scale.y) < 0.15:
		hero_holder.scale.y = 0.15 * want

func _pcol() -> Color:
	return RED if pol > 0 else BLUE

# ── Engel üretimi ──────────────────────────────────────────────────────────
func _difficulty() -> float:
	return clamp(dist / PX_PER_M / 900.0, 0.0, 1.0)

func _generate() -> void:
	while next_x < dist + 480.0 + 500.0:
		_chunk()
	# geride kalanları temizle
	while not obstacles.is_empty() and obstacles[0]["x"] + obstacles[0]["w"] < dist - HERO_X - 60:
		obstacles.pop_front()
	while not coin_list.is_empty() and coin_list[0]["x"] < dist - HERO_X - 40:
		coin_list.pop_front()

func _chunk() -> void:
	var d = _difficulty()
	var v = min(speed + 60.0, SPEED_MAX)
	var flip_px = v * lerp(0.62, 0.5, d) + 46.0     # bir raydan ötekine geçiş mesafesi + pay
	var gap = v * lerp(0.95, 0.5, d) + 40.0
	var roll = randf()
	var x = next_x
	if roll < 0.24:
		# tek blok
		var s = 1 if randf() < 0.5 else -1
		var w = randf_range(40, 70)
		_spike(x, w, s, randf_range(120, 175))
		_coins_lane(x - 40, x + w + 40, -s, 3)
		next_x = x + w + gap
	elif roll < 0.44:
		# zikzak
		var n = 2 + int(d * 3.0 + randf() * 1.5)
		var s = 1 if randf() < 0.5 else -1
		for i in n:
			var w = randf_range(40, 56)
			_spike(x, w, s, randf_range(130, 180))
			_coins_lane(x, x + w, -s, 2)
			x += w + flip_px
			s = -s
		next_x = x + gap * 0.6
	elif roll < 0.62:
		# renk kapısı, ardından o rengin rayında blok: kapıdan geçince hemen dön
		var c = 1 if randf() < 0.5 else -1
		_gate(x, c)
		_coins_lane(x - 90, x - 20, c, 2)
		if d > 0.15 or randf() < 0.5:
			var w = randf_range(44, 64)
			_spike(x + 24 + flip_px, w, c, randf_range(140, 180))
			next_x = x + 24 + flip_px + w + gap
		else:
			next_x = x + 24 + gap
	elif roll < 0.76:
		# ortada blok: raylardan birinde ol
		var w = randf_range(50, 90)
		var fh = randf_range(90, 150)
		obstacles.append({"kind": "float", "x": x, "w": w, "y0": cy - fh * 0.5, "y1": cy + fh * 0.5, "c": 0, "done": false})
		_coins_lane(x, x + w, 1, 2)
		_coins_lane(x, x + w, -1, 2)
		next_x = x + w + gap
	elif roll < 0.88 and d > 0.1:
		# çift kapı: önce bir renk, sonra öteki
		var c = 1 if randf() < 0.5 else -1
		_gate(x, c)
		_gate(x + 24 + flip_px * 1.08, -c)
		next_x = x + 48 + flip_px * 1.08 + gap
	else:
		# tünel: uzun blok bir rayda, coin'ler öbüründe
		var s = 1 if randf() < 0.5 else -1
		var w = randf_range(160, 260 + d * 120)
		_spike(x, w, s, randf_range(120, 165))
		_coins_lane(x, x + w, -s, int(w / 70.0))
		next_x = x + w + gap

func _spike(x: float, w: float, side: int, h: float) -> void:
	var y0 = top_y if side > 0 else bot_y - h
	obstacles.append({"kind": "spike", "x": x, "w": w, "y0": y0, "y1": y0 + h, "c": side, "done": false})

func _gate(x: float, c: int) -> void:
	obstacles.append({"kind": "gate", "x": x, "w": 24.0, "y0": top_y, "y1": bot_y, "c": c, "done": false})

func _coins_lane(x0: float, x1: float, side: int, n: int) -> void:
	var y = lane_top if side > 0 else lane_bot
	n = max(1, n)
	for i in n:
		var x = lerp(x0, x1, (i + 0.5) / n)
		coin_list.append({"x": x, "y": y, "got": false})

# ── Çarpışma ───────────────────────────────────────────────────────────────
func _collide() -> void:
	var hx = dist   # kahramanın dünya x'i (ekranda HERO_X)
	for c in coin_list:
		if not c["got"] and abs(c["x"] - hx) < 24 and abs(c["y"] - hy) < 30:
			c["got"] = true
			coins += 1
			hud.set_right("💰 %d" % coins)
			SoundManager.play_sfx("coin", -10.0, randf_range(0.95, 1.08))
			for i in 4:
				_part(Vector2(HERO_X, hy), Vector2(randf_range(-80, 80), randf_range(-80, 80)), Color(1.0, 0.85, 0.2), 0.35, 2.2)
	for o in obstacles:
		if o["x"] > hx + R or o["x"] + o["w"] < hx - R:
			continue
		if o["kind"] == "gate":
			if pol != int(o["c"]):
				if invuln <= 0.0:
					_die()
					return
			elif not o["done"]:
				o["done"] = true
				gates += 1
				SoundManager.play_sfx("gate", -9.0, 1.0 + min(gates, 20) * 0.01)
				for i in 10:
					_part(Vector2(HERO_X, randf_range(top_y, bot_y)), Vector2(randf_range(-200, -60), randf_range(-30, 30)), _pcol(), 0.4, 2.0)
			continue
		if invuln > 0.0:
			continue
		var cx = clamp(hx, o["x"], o["x"] + o["w"])
		var cyy = clamp(hy, o["y0"], o["y1"])
		if Vector2(hx - cx, hy - cyy).length() < R * 0.9:
			_die()
			return

func _die() -> void:
	alive = false
	shake = 0.9
	SoundManager.play_sfx("zap", -2.0)
	if hero and hero.has_method("play_death"):
		hero.play_death("laser")
	for i in 36:
		var a = randf() * TAU
		_part(Vector2(HERO_X, hy), Vector2(cos(a), sin(a)) * randf_range(80, 420), SPARK if i % 2 == 0 else _pcol(), randf_range(0.4, 0.9), randf_range(2, 4))
	Input.vibrate_handheld(120)
	await get_tree().create_timer(1.1).timeout
	_show_result()

func _show_result() -> void:
	over = true
	var m = int(dist / PX_PER_M)
	var nb = m > best
	hud.show_result({
		"title": "RUN OVER", "value": "%d m" % m,
		"best": "%d m" % max(best, m), "new_best": nb and m > 0,
		"coins": coins, "extra": "%d gates" % gates,
		"can_continue": not continued and m >= 20, "on_continue": _continue,
	})
	# Sonuç her ölümde kaydedilir; devam edilirse daha uzun mesafe yeni sonuç olarak gönderilir.
	_bank(m)

var _banked_m := 0
var _banked_coins := 0
func _bank(m: int) -> void:
	var new_coins = coins - _banked_coins
	_banked_coins = coins
	if new_coins > 0:
		Progress.data["coins_total"] = int(Progress.data["coins_total"]) + new_coins
		Progress.add_coins(new_coins, "Dash")
		Progress._check_coins()
	if m > _banked_m and m > 0:
		_banked_m = m
		Progress.on_arcade_result("dash", m, t)

func _continue() -> void:
	continued = true
	over = false
	alive = true
	invuln = 1.8
	AnalyticsManager.design_event("Arcade:Dash:Continue")
	# kahramanın önündeki engeller temizlenir
	var keep: Array = []
	for o in obstacles:
		if o["x"] > dist + 700 or o["x"] + o["w"] < dist - HERO_X:
			keep.append(o)
	obstacles = keep
	next_x = max(next_x, dist + 700)
	_spawn_hero()
	hero_holder.scale.y = -1.0 if pol > 0 else 1.0
	hy = lane_top if pol > 0 else lane_bot
	vy = 0.0

# ── Parçacıklar ────────────────────────────────────────────────────────────
func _part(p: Vector2, v: Vector2, col: Color, life: float, r: float) -> void:
	if parts.size() > 220:
		return
	parts.append({"p": p, "v": v, "life": life, "max": life, "col": col, "r": r})

func _update_parts(delta: float) -> void:
	var keep: Array = []
	for p in parts:
		p["life"] -= delta
		if p["life"] > 0:
			p["p"] += p["v"] * delta
			p["v"] *= 0.94
			keep.append(p)
	parts = keep

# ── Çizim ──────────────────────────────────────────────────────────────────
func _sx(wx: float) -> float:
	return wx - dist + HERO_X

func _draw() -> void:
	var tm = Time.get_ticks_msec() / 1000.0
	draw_rect(Rect2(-20, -20, 520, vh + 40), Color(0.02, 0.02, 0.07))
	# koridor içi hafif renk geçişi (üst kırmızımsı, alt mavimsi)
	for i in 12:
		var y = lerp(top_y, bot_y, i / 12.0)
		var c = RED.lerp(BLUE, i / 11.0)
		draw_rect(Rect2(-20, y, 520, CORRIDOR / 12.0 + 1), Color(c.r, c.g, c.b, 0.045))
	for s in stars:
		var x = fposmod(s["x"] - dist * s["d"], 480.0)
		draw_circle(Vector2(x, s["y"]), s["s"], Color(0.7, 0.8, 1.0, 0.25 + s["d"]))
	# ızgara çizgileri (derinlik)
	var gx = fposmod(-dist * 0.6, 80.0)
	while gx < 480:
		draw_line(Vector2(gx, top_y), Vector2(gx, bot_y), Color(0.5, 0.6, 1.0, 0.05), 1.0)
		gx += 80.0
	_draw_housing(tm)
	_draw_rail(top_y, RED, -1, tm)
	_draw_rail(bot_y, BLUE, 1, tm)
	# en iyi mesafe çizgisi
	if best > 0:
		var bx = _sx(best * PX_PER_M)
		if bx > -10 and bx < 490:
			for yy in range(int(top_y), int(bot_y), 14):
				draw_line(Vector2(bx, yy), Vector2(bx, yy + 7), Color(1.0, 0.85, 0.3, 0.7), 2.0)
			draw_string(ThemeDB.fallback_font, Vector2(bx + 4, top_y + 14), "BEST", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.85, 0.3, 0.9))
	for c in coin_list:
		if c["got"]:
			continue
		var x = _sx(c["x"])
		if x < -20 or x > 500:
			continue
		var p = Vector2(x, c["y"] + sin(tm * 4.0 + c["x"] * 0.02) * 3.0)
		draw_circle(p, 13, Color(1.0, 0.8, 0.0, 0.16))
		draw_circle(p, 9.5, Color(1.0, 0.75, 0.0))
		draw_circle(p, 7, Color(1.0, 0.88, 0.3))
		draw_rect(Rect2(p.x - 1.5, p.y - 5, 3, 10), Color(0.85, 0.55, 0.0))
	for o in obstacles:
		var x = _sx(o["x"])
		if x > 500 or x + o["w"] < -20:
			continue
		match o["kind"]:
			"gate": _draw_gate(x, o, tm)
			_: _draw_block(x, o, tm)
	# kahramanın kutup halesi
	var hp = Vector2(HERO_X, hy)
	var pc = _pcol()
	if alive or not started:
		var pulse = 0.5 + 0.5 * sin(tm * 8.0)
		draw_circle(hp, 26 + pulse * 3, Color(pc.r, pc.g, pc.b, 0.14))
		draw_arc(hp, 24 + pulse * 2, 0, TAU, 32, Color(pc.r, pc.g, pc.b, 0.8 if invuln <= 0 or int(tm * 12) % 2 == 0 else 0.2), 2.5)
		# rayına doğru alan çizgileri
		var ry = top_y if pol > 0 else bot_y
		for k in 3:
			var f = fmod(tm * 2.2 + k / 3.0, 1.0)
			var yy = lerp(hy, ry, f)
			draw_line(Vector2(HERO_X - 10, yy), Vector2(HERO_X + 10, yy), Color(pc.r, pc.g, pc.b, 0.35 * (1.0 - f)), 2.0)
	for p in parts:
		var a = p["life"] / p["max"]
		var c: Color = p["col"]
		draw_circle(p["p"], p["r"] * (0.5 + a * 0.5), Color(c.r, c.g, c.b, a))

# Koridorun dışı: rayların mıknatıs gövdesi (üstte kırmızı, altta mavi tonlu kaburgalı metal), kenara doğru söner
func _draw_housing(tm: float) -> void:
	var hh = min(top_y - 26.0, 220.0)
	for side in [-1, 1]:
		var col = RED if side < 0 else BLUE
		var edge = top_y - 26.0 if side < 0 else bot_y + 26.0
		for i in 10:
			var f = i / 10.0
			var y = edge - hh * (f + 0.1) if side < 0 else edge + hh * f
			draw_rect(Rect2(-20, y, 520, hh * 0.1 + 1), Color(col.r * 0.2, col.g * 0.2, col.b * 0.26, 0.55 * (1.0 - f)))
		var x = fposmod(-dist * 0.85, 64.0) - 64.0
		while x < 500:
			var y0 = edge - hh if side < 0 else edge
			draw_rect(Rect2(x, y0, 6, hh), Color(col.r, col.g, col.b, 0.07))
			draw_circle(Vector2(x + 3, edge + (-14 if side < 0 else 14)), 3.0, Color(col.r, col.g, col.b, 0.35))
			x += 64.0
		# yavaş akan alan çizgileri
		for k in 3:
			var f2 = fmod(tm * 0.35 + k / 3.0, 1.0)
			var yy = edge - hh * f2 if side < 0 else edge + hh * f2
			draw_line(Vector2(-20, yy), Vector2(500, yy), Color(col.r, col.g, col.b, 0.12 * (1.0 - f2)), 2.0)

func _draw_rail(edge: float, col: Color, outward: int, tm: float) -> void:
	# ray: ekranın kenarına doğru kalın mıknatıs şeridi; ince parlak iç kenar
	var h = 26.0
	var y0 = edge - h if outward < 0 else edge
	draw_rect(Rect2(-20, y0, 520, h), Color(col.r * 0.25, col.g * 0.25, col.b * 0.3))
	var off = fposmod(-dist, 48.0)
	var x = off - 48
	while x < 500:
		draw_rect(Rect2(x, y0 + 4, 24, h - 8), Color(col.r * 0.55, col.g * 0.55, col.b * 0.6, 0.9))
		# + / − işaretleri
		var mc = Vector2(x + 12, y0 + h * 0.5)
		draw_line(mc - Vector2(5, 0), mc + Vector2(5, 0), Color(1, 1, 1, 0.55), 2.0)
		if outward < 0:
			draw_line(mc - Vector2(0, 5), mc + Vector2(0, 5), Color(1, 1, 1, 0.55), 2.0)
		x += 48.0
	var glow = 0.55 + 0.25 * sin(tm * 3.0)
	draw_rect(Rect2(-20, edge - 1.5, 520, 3), Color(col.r, col.g, col.b, glow))
	draw_rect(Rect2(-20, edge - (6 if outward > 0 else -3), 520, 3), Color(col.r, col.g, col.b, 0.18))

func _draw_block(x: float, o: Dictionary, tm: float) -> void:
	var r = Rect2(x, o["y0"], o["w"], o["y1"] - o["y0"])
	draw_rect(r.grow(5), Color(SPARK.r, SPARK.g, SPARK.b, 0.1))
	draw_rect(r, Color(0.1, 0.09, 0.14))
	draw_rect(r.grow(-4), Color(0.17, 0.15, 0.22))
	# tehlike çizgileri
	var yy = r.position.y + 8
	while yy < r.end.y - 8:
		draw_line(Vector2(r.position.x + 6, yy), Vector2(r.end.x - 6, yy + 6), Color(1.0, 0.75, 0.2, 0.25), 3.0)
		yy += 16
	draw_rect(r, Color(SPARK.r, SPARK.g, SPARK.b, 0.85), false, 2.0)
	# kıvılcım arkları (kenarlarda zıplayan zikzak)
	var seed_v = int(tm * 14.0) + int(o["x"])
	var rng = RandomNumberGenerator.new()
	rng.seed = seed_v
	for k in 2:
		var side = rng.randi() % 2
		var ex = r.position.x if side == 0 else r.end.x
		var pts = PackedVector2Array()
		var y = rng.randf_range(r.position.y, r.end.y - 30)
		for j in 5:
			pts.append(Vector2(ex + rng.randf_range(-7, 7), y + j * 7))
		draw_polyline(pts, Color(1, 1, 0.85, 0.9), 1.6)

func _draw_gate(x: float, o: Dictionary, tm: float) -> void:
	var col = RED if int(o["c"]) > 0 else BLUE
	var done = bool(o["done"])
	var a = 0.25 if done else 0.45
	var r = Rect2(x, top_y, o["w"], bot_y - top_y)
	draw_rect(r.grow_individual(14, 0, 14, 0), Color(col.r, col.g, col.b, a * 0.25))
	draw_rect(r, Color(col.r, col.g, col.b, a))
	# akan tarama çizgileri
	var dir = -1.0 if int(o["c"]) > 0 else 1.0
	for k in 9:
		var f = fposmod(tm * 0.9 * dir + k / 9.0, 1.0)
		var yy = lerp(top_y, bot_y, f)
		draw_line(Vector2(x, yy), Vector2(x + o["w"], yy), Color(1, 1, 1, 0.35 * a * 2), 2.0)
	draw_line(Vector2(x, top_y), Vector2(x, bot_y), Color(col.r, col.g, col.b, 0.95), 2.0)
	draw_line(Vector2(x + o["w"], top_y), Vector2(x + o["w"], bot_y), Color(col.r, col.g, col.b, 0.95), 2.0)
	# yayıcı başlıklar ve ortada renk işareti
	for ey in [top_y, bot_y]:
		draw_rect(Rect2(x - 8, ey - 9, o["w"] + 16, 18), Color(0.12, 0.12, 0.18))
		draw_rect(Rect2(x - 8, ey - 9, o["w"] + 16, 18), Color(col.r, col.g, col.b, 0.9), false, 2.0)
	var mc = Vector2(x + o["w"] * 0.5, cy)
	draw_circle(mc, 15, Color(0.05, 0.05, 0.1, 0.9))
	draw_arc(mc, 15, 0, TAU, 24, col, 3.0)
	draw_line(mc - Vector2(6, 0), mc + Vector2(6, 0), Color(1, 1, 1), 2.5)
	if int(o["c"]) > 0:
		draw_line(mc - Vector2(0, 6), mc + Vector2(0, 6), Color(1, 1, 1), 2.5)
