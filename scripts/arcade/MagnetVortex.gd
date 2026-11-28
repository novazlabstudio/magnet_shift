extends Node2D

# 🌀 MAGNET VORTEX — ARCADE yan modu (kampanyadan tamamen ayrı, yukarıdan bakış, 60 saniyelik tur).
# Parmağını basılı tutup sürükle: dev mıknatıs parmağın biraz üstünde gelir, yakındaki hurdayı (cıvata, somun,
# dişli, coin) çeker ve etrafına yapıştırır. Yükü alttaki girdaba (VORTEX) götür: hepsi öğütülür, puan =
# değerler toplamı × yük çarpanı (büyük yük = büyük çarpan). Bırakınca yük saçılır.
#   💣 Bomba da metaldir: yapışınca fitili yanar. Patlamadan önce parmağını kaldırıp at; girdaba girerse yük yanar.
#   ⏱ Saat: girdaba atılınca +5 sn. 💰 coin: cüzdana gider. ✨ altın cıvata: çok puan.
# Fizik motoru yok: tüm parçalar tek düğümde simüle edilip çizilir.

const ROUND_SEC := 60.0
const LOAD_MAX := 26
const ATTRACT_R := 150.0
const FINGER_OFFSET := Vector2(0, -78)   # mıknatıs parmağın altında kalmasın
const FUSE := 2.6
const STUN := 1.0
const CLOCK_BONUS_MAX := 20.0   # saatlerle en fazla +20 sn (tur ≤ 80 sn; sunucu sınırı 130)
const CRUSHER_R := 58.0
const ITEM := {
	"bolt": {"v": 10, "r": 11.0}, "nut": {"v": 10, "r": 10.0}, "gear": {"v": 20, "r": 14.0},
	"coin": {"v": 15, "r": 11.0}, "gold": {"v": 80, "r": 12.0}, "bomb": {"v": 0, "r": 13.0}, "clock": {"v": 5, "r": 12.0},
}

var vh := 854.0
var arena := Rect2()
var crusher := Vector2()
var started := false
var over := false
var time_left := ROUND_SEC
var played := 0.0
var score := 0
var coins := 0
var best := 0
var biggest := 0
var best_announced := false

var touching := false
var finger := Vector2()
var mpos := Vector2()
var mvel := Vector2()
var stun := 0.0
var cluster_rot := 0.0
var items: Array = []
var parts: Array = []
var rings: Array = []        # şok halkaları {p, t, max, col, r}
var shake := 0.0
var spawn_t := 0.0
var mag_vis: Node2D
var hud: ArcadeHUD
var _tick_t := 0.0
var clock_bonus := 0.0

func _ready() -> void:
	vh = get_viewport().get_visible_rect().size.y
	var top = ScreenUtil_safe_top() + 80.0
	arena = Rect2(14, top, 452, vh - top - 14)
	crusher = Vector2(240, arena.end.y - 96)
	mpos = Vector2(240, arena.position.y + arena.size.y * 0.42)
	best = Progress.arcade_best("vortex")
	mag_vis = Node2D.new()
	mag_vis.set_script(load("res://scripts/MagnetVisual.gd"))
	mag_vis.level_color = Color(0.3, 0.85, 1.0)
	mag_vis.scale = Vector2(1.25, 1.25)
	mag_vis.z_index = 3
	add_child(mag_vis)
	for i in 12:
		_spawn(true)
	hud = ArcadeHUD.new().setup("vortex")
	add_child(hud)
	_hud()
	hud.show_intro("🌀 MAGNET VORTEX", [
		"HOLD & DRAG to pull scrap metal",
		"Drop your load into the VORTEX",
		"Bigger loads = bigger multiplier",
		"💣 Bombs stick too: LET GO to throw them!",
	], "TOUCH TO START")
	AnalyticsManager.design_event("Arcade:Vortex:Open")

func ScreenUtil_safe_top() -> float:
	return preload("res://scripts/ScreenUtil.gd").safe_top(self)

func _hud() -> void:
	hud.set_main(OnlineBoard._thousands(score))
	var tl = int(ceil(time_left))
	hud.set_sub(("⏱ %d s" % tl) + ("   ·   BEST %s" % OnlineBoard._thousands(best) if best > 0 else ""))
	hud.set_right("💰 %d" % coins)
	hud.sub_lbl.add_theme_color_override("font_color", Color(1.0, 0.35, 0.3) if time_left < 10.0 and int(time_left * 4) % 2 == 0 else Color(0.3, 0.9, 1.0, 0.9))

# ── Girdi ──────────────────────────────────────────────────────────────────
func _unhandled_input(event: InputEvent) -> void:
	if over or get_tree().paused:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if not started:
				started = true
				hud.hide_intro()
			touching = true
			finger = event.position
		else:
			_release()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and touching:
		finger = event.position

func _release() -> void:
	if not touching:
		return
	touching = false
	var n = 0
	for it in items:
		if it["state"] == "stuck":
			var out = (it["p"] - mpos).normalized()
			it["state"] = "free"
			it["v"] = mvel * 0.55 + out * randf_range(140, 220)
			n += 1
	if n > 0:
		SoundManager.play_sfx("flip", -12.0, 0.7)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED and started and not over and hud and not hud.is_paused():
		_release()
		hud.toggle_pause()

# ── Döngü ──────────────────────────────────────────────────────────────────
func _process(delta: float) -> void:
	delta = min(delta, 0.05)
	shake = max(0.0, shake - delta * 2.5)
	stun = max(0.0, stun - delta)
	_update_fx(delta)
	if started and not over:
		played += delta
		time_left -= delta
		_tick_t -= delta
		if time_left < 10.0 and _tick_t <= 0.0 and time_left > 0:
			_tick_t = 1.0
			SoundManager.play_sfx("flip", -10.0, 1.6)
		if time_left <= 0.0:
			time_left = 0.0
			_end()
		_spawner(delta)
	_move_magnet(delta)
	_update_items(delta)
	if started and not over:
		_check_crusher()
	mag_vis.position = mpos
	mag_vis.set_active(_on())
	mag_vis.modulate = Color(1, 1, 1, 0.45 if stun > 0 else 1.0)
	position = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake * 9.0
	if hud:
		_hud()
	queue_redraw()

func _on() -> bool:
	return touching and stun <= 0.0 and started and not over

func _load() -> int:
	var n = 0
	for it in items:
		if it["state"] == "stuck":
			n += 1
	return n

func _move_magnet(delta: float) -> void:
	var prev = mpos
	if touching:
		var target = finger + FINGER_OFFSET
		target.x = clamp(target.x, arena.position.x + 30, arena.end.x - 30)
		target.y = clamp(target.y, arena.position.y + 30, arena.end.y - 30)
		var rate = 13.0 - _load() * 0.22
		mpos = mpos.lerp(target, 1.0 - exp(-rate * delta))
	mvel = (mpos - prev) / max(delta, 0.001)
	cluster_rot += delta * (1.3 if _on() else 0.4)

# ── Parçalar ───────────────────────────────────────────────────────────────
func _spawner(delta: float) -> void:
	spawn_t -= delta
	var free_n = 0
	for it in items:
		if it["state"] == "free":
			free_n += 1
	var want = 12 + int(played * 0.12)
	if spawn_t <= 0.0 and free_n < min(want, 22):
		_spawn(false)
		spawn_t = randf_range(0.18, 0.45)

func _pick_kind() -> String:
	var bomb_p = 0.07 + 0.15 * clamp(played / ROUND_SEC, 0.0, 1.0)
	var r = randf()
	if r < bomb_p: return "bomb"
	r -= bomb_p
	if r < 0.035: return "gold"
	r -= 0.035
	if r < 0.02 and time_left < 40.0 and clock_bonus < CLOCK_BONUS_MAX: return "clock"
	r -= 0.02
	if r < 0.1: return "coin"
	r -= 0.1
	if r < 0.2: return "gear"
	return "bolt" if randf() < 0.55 else "nut"

func _spawn(inside: bool) -> void:
	var kind = "bolt" if inside and randf() < 0.5 else _pick_kind()
	if inside and kind == "bomb":
		kind = "nut"
	var p: Vector2
	var v: Vector2
	if inside:
		p = Vector2(randf_range(arena.position.x + 40, arena.end.x - 40), randf_range(arena.position.y + 40, crusher.y - 90))
		v = Vector2(randf_range(-30, 30), randf_range(-30, 30))
	else:
		var side = randi() % 3
		match side:
			0: p = Vector2(arena.position.x - 10, randf_range(arena.position.y + 40, crusher.y - 60))
			1: p = Vector2(arena.end.x + 10, randf_range(arena.position.y + 40, crusher.y - 60))
			_: p = Vector2(randf_range(arena.position.x + 40, arena.end.x - 40), arena.position.y - 10)
		var aim = Vector2(randf_range(120, 360), randf_range(arena.position.y + 80, crusher.y - 80))
		v = (aim - p).normalized() * randf_range(45, 95)
	items.append({"p": p, "v": v, "kind": kind, "state": "free", "ang": 0.0, "rad": 0.0, "fuse": -1.0,
		"rot": randf() * TAU, "spin": randf_range(-2.5, 2.5), "sink": 0.0, "from": Vector2(),
		"life": randf_range(9.0, 13.0)})

func _update_items(delta: float) -> void:
	var on = _on()
	var load_n = _load()
	var att_r = ATTRACT_R + load_n * 2.0
	var stick_r = 30.0 + sqrt(float(load_n)) * 9.0
	var keep: Array = []
	for it in items:
		var st = it["state"]
		it["rot"] += it["spin"] * delta
		# kimsenin almadığı bomba bir süre sonra kendiliğinden kurulur ve yerinde patlar (alan bombayla dolmasın)
		if it["kind"] == "bomb" and it["fuse"] < 0.0 and st == "free":
			it["life"] -= delta
			if it["life"] <= 0.0:
				it["fuse"] = FUSE
		if it["fuse"] > 0.0:
			it["fuse"] -= delta
			if it["fuse"] <= 0.0:
				_explode(it)
				continue
		if st == "free":
			var d = it["p"].distance_to(mpos)
			if on and d < att_r and load_n < LOAD_MAX:
				var dir = (mpos - it["p"]).normalized()
				it["v"] += dir * (700.0 * (1.0 - d / att_r) + 260.0) * delta
				it["v"] *= 1.0 - 1.5 * delta
				if d < stick_r:
					it["state"] = "stuck"
					it["rad"] = 26.0 + sqrt(float(load_n)) * 9.5 + randf_range(-3, 3)
					it["ang"] = (it["p"] - mpos).angle() - cluster_rot
					load_n += 1
					stick_r = 30.0 + sqrt(float(load_n)) * 9.0
					SoundManager.play_sfx("coin" if it["kind"] == "coin" else "flip", -16.0, randf_range(1.6, 2.0))
					if it["kind"] == "bomb" and it["fuse"] < 0.0:
						it["fuse"] = FUSE
			else:
				it["v"] *= 1.0 - 0.35 * delta
				if it["v"].length() < 25.0:
					it["v"] = it["v"].normalized() * 25.0 if it["v"].length() > 0.1 else Vector2(randf_range(-1, 1), randf_range(-1, 1)).normalized() * 25.0
			it["p"] += it["v"] * delta
			_bounce(it)
			# serbest parçalar girdaba kendiliğinden düşmez: hafifçe dışarı itilir (puan yalnızca mıknatısla)
			if it["p"].distance_to(crusher) < CRUSHER_R * 0.5 and it["kind"] != "bomb":
				it["v"] += (it["p"] - crusher).normalized() * 200.0 * delta
		elif st == "stuck":
			if not on:
				it["state"] = "free"
			else:
				var target = mpos + Vector2(it["rad"], 0).rotated(it["ang"] + cluster_rot)
				it["p"] = it["p"].lerp(target, 1.0 - exp(-18.0 * delta))
				it["v"] = mvel
		elif st == "sink":
			it["sink"] += delta / 0.38
			var k = clamp(it["sink"], 0.0, 1.0)
			var spiral = Vector2(1, 0).rotated(it["rot"] * 2.0) * (1.0 - k) * 30.0
			it["p"] = it["from"].lerp(crusher, k * k) + spiral * (1.0 - k)
			if k >= 1.0:
				continue
		keep.append(it)
	# bu karede patlayan bombanın yaktığı parçalar ("dead") listeden çıkar
	items = keep.filter(func(x): return x["state"] != "dead")

func _bounce(it: Dictionary) -> void:
	var r = ITEM[it["kind"]]["r"]
	var p: Vector2 = it["p"]
	var v: Vector2 = it["v"]
	if p.x < arena.position.x + r and v.x < 0: v.x = -v.x * 0.8
	if p.x > arena.end.x - r and v.x > 0: v.x = -v.x * 0.8
	if p.y < arena.position.y + r and v.y < 0: v.y = -v.y * 0.8
	if p.y > arena.end.y - r and v.y > 0: v.y = -v.y * 0.8
	it["v"] = v

func _check_crusher() -> void:
	if not _on() or mpos.distance_to(crusher) > CRUSHER_R + 12.0:
		return
	var batch: Array = []
	for it in items:
		if it["state"] == "stuck":
			batch.append(it)
	if batch.is_empty():
		return
	var has_bomb = false
	var pts = 0
	var c = 0
	var clocks = 0
	for it in batch:
		it["state"] = "sink"
		it["sink"] = 0.0
		it["from"] = it["p"]
		pts += int(ITEM[it["kind"]]["v"])
		match it["kind"]:
			"bomb": has_bomb = true
			"coin": c += 1
			"clock": clocks += 1
	if has_bomb:
		for it in batch:
			it["fuse"] = -1.0
		_boom(crusher, true)
		hud.float_text("💥 BOMB IN THE VORTEX!", crusher + Vector2(0, -90), Color(1.0, 0.45, 0.3), 18)
		AnalyticsManager.design_event("Arcade:Vortex:BombFed")
		return
	var n = batch.size()
	var mult = min(1.0 + 0.12 * (n - 1), 4.0)
	var gain = int(round(pts * mult))
	score += gain
	coins += c
	biggest = max(biggest, n)
	if clocks > 0:
		var add = min(5.0 * clocks, CLOCK_BONUS_MAX - clock_bonus)
		clock_bonus += add
		time_left += add
		hud.float_text("⏱ +%d s" % int(add), crusher + Vector2(0, -120), Color(0.5, 1.0, 0.9), 18)
	SoundManager.play_sfx("crush", -5.0, 0.9 + min(n, 20) * 0.02)
	hud.float_text("+%d   x%.1f" % [gain, mult] if n > 1 else "+%d" % gain, crusher + Vector2(0, -80),
		Color(1.0, 0.9, 0.4) if mult < 2.5 else Color(1.0, 0.55, 1.0), 20 if mult < 2.5 else 26)
	rings.append({"p": crusher, "t": 0.0, "max": 0.5, "col": Color(0.4, 0.9, 1.0), "r": CRUSHER_R * 2.2})
	for i in 14:
		var a = randf() * TAU
		_part(crusher, Vector2(cos(a), sin(a)) * randf_range(60, 200), Color(0.5, 0.95, 1.0), 0.5, 2.5)
	if best > 0 and not best_announced and score > best:
		best_announced = true
		hud.float_text("⭐ NEW BEST!", Vector2(240, arena.position.y + 70), Color(1.0, 0.85, 0.3), 22)
		SoundManager.play_sfx("trophy", -6.0)

func _explode(bomb: Dictionary) -> void:
	var stuck = bomb["state"] == "stuck"
	_boom(bomb["p"], stuck)
	# yakındaki serbest parçalar savrulur
	for it in items:
		if it == bomb or it["state"] != "free":
			continue
		var d = it["p"].distance_to(bomb["p"])
		if d < 140.0:
			it["v"] += (it["p"] - bomb["p"]).normalized() * (420.0 * (1.0 - d / 140.0) + 80.0)
	if not stuck and mpos.distance_to(bomb["p"]) < 70.0:
		stun = max(stun, 0.6)

# Yükteki bomba patlarsa (ya da girdaba girerse) tüm yük yanar, mıknatıs kısa süre çalışmaz.
func _boom(at: Vector2, lose_load: bool) -> void:
	shake = 0.9
	SoundManager.play_sfx("boom", -2.0)
	Input.vibrate_handheld(150)
	rings.append({"p": at, "t": 0.0, "max": 0.45, "col": Color(1.0, 0.6, 0.2), "r": 160.0})
	for i in 30:
		var a = randf() * TAU
		_part(at, Vector2(cos(a), sin(a)) * randf_range(80, 380), Color(1.0, randf_range(0.3, 0.8), 0.1), randf_range(0.4, 0.8), randf_range(2, 4.5))
	if lose_load:
		var lost = 0
		for it in items:
			if it["state"] == "stuck" or it["state"] == "sink":
				it["state"] = "dead"
				lost += 1
		items = items.filter(func(x): return x["state"] != "dead")
		stun = STUN
		if lost > 1:
			hud.float_text("LOAD LOST!", mpos + Vector2(0, -60), Color(1.0, 0.4, 0.3), 20)

# ── Tur sonu ───────────────────────────────────────────────────────────────
func _end() -> void:
	over = true
	touching = false
	for it in items:
		if it["state"] == "stuck":
			it["state"] = "free"
	SoundManager.play_sfx("level_clear", -6.0)
	var nb = score > best and score > 0
	if coins > 0:
		Progress.data["coins_total"] = int(Progress.data["coins_total"]) + coins
		Progress.add_coins(coins, "Vortex")
		Progress._check_coins()
	if score > 0:
		Progress.on_arcade_result("vortex", score, played)
	await get_tree().create_timer(0.7).timeout
	hud.show_result({"title": "TIME'S UP", "value": OnlineBoard._thousands(score),
		"best": OnlineBoard._thousands(max(best, score)), "new_best": nb,
		"coins": coins, "extra": "biggest load %d" % biggest, "can_continue": false})

# ── Efektler ───────────────────────────────────────────────────────────────
func _part(p: Vector2, v: Vector2, col: Color, life: float, r: float) -> void:
	if parts.size() > 240:
		return
	parts.append({"p": p, "v": v, "life": life, "max": life, "col": col, "r": r})

func _update_fx(delta: float) -> void:
	var keep: Array = []
	for p in parts:
		p["life"] -= delta
		if p["life"] > 0:
			p["p"] += p["v"] * delta
			p["v"] *= 0.93
			keep.append(p)
	parts = keep
	var kr: Array = []
	for r in rings:
		r["t"] += delta
		if r["t"] < r["max"]:
			kr.append(r)
	rings = kr

# ── Çizim ──────────────────────────────────────────────────────────────────
func _draw() -> void:
	var tm = Time.get_ticks_msec() / 1000.0
	draw_rect(Rect2(-20, -20, 520, vh + 40), Color(0.02, 0.03, 0.06))
	# metal zemin: ızgara + perçinler
	draw_rect(arena, Color(0.05, 0.07, 0.11))
	var gx = arena.position.x
	while gx < arena.end.x:
		draw_line(Vector2(gx, arena.position.y), Vector2(gx, arena.end.y), Color(0.3, 0.6, 0.9, 0.06), 1.0)
		gx += 48.0
	var gy = arena.position.y
	while gy < arena.end.y:
		draw_line(Vector2(arena.position.x, gy), Vector2(arena.end.x, gy), Color(0.3, 0.6, 0.9, 0.06), 1.0)
		gy += 48.0
	draw_rect(arena, Color(0.3, 0.85, 1.0, 0.5), false, 2.0)
	for c in [arena.position, Vector2(arena.end.x, arena.position.y), Vector2(arena.position.x, arena.end.y), arena.end]:
		draw_circle(c, 6, Color(0.3, 0.85, 1.0, 0.6))
	_draw_vortex(tm)
	# mıknatıs alanı
	if _on():
		var att = ATTRACT_R + _load() * 2.0
		draw_circle(mpos, att, Color(0.3, 0.85, 1.0, 0.05))
		for k in 3:
			var f = fmod(tm * 1.4 + k / 3.0, 1.0)
			draw_arc(mpos, att * (1.0 - f), 0, TAU, 48, Color(0.4, 0.9, 1.0, 0.25 * f), 2.0)
	elif not touching and started and not over:
		draw_arc(mpos, 34, 0, TAU, 32, Color(0.6, 0.7, 0.9, 0.25), 1.5)
	if stun > 0:
		draw_arc(mpos, 42, tm * 6.0, tm * 6.0 + PI * 1.2, 16, Color(1.0, 0.5, 0.2, 0.8), 3.0)
	for it in items:
		_draw_item(it, tm)
	for r in rings:
		var f = r["t"] / r["max"]
		var c: Color = r["col"]
		draw_arc(r["p"], r["r"] * f, 0, TAU, 48, Color(c.r, c.g, c.b, 0.7 * (1.0 - f)), 4.0)
	for p in parts:
		var a = p["life"] / p["max"]
		var c: Color = p["col"]
		draw_circle(p["p"], p["r"] * (0.5 + a * 0.5), Color(c.r, c.g, c.b, a))
	# yük göstergesi (mıknatısın altında)
	var n = _load()
	if n > 0:
		var mult = min(1.0 + 0.12 * (n - 1), 4.0)
		var txt = "%d  x%.1f" % [n, mult]
		draw_string(ThemeDB.fallback_font, mpos + Vector2(-30, 62 + sqrt(float(n)) * 9.0), txt, HORIZONTAL_ALIGNMENT_CENTER, 60, 14,
			Color(1.0, 0.9, 0.4) if mult < 2.5 else Color(1.0, 0.55, 1.0))

func _draw_vortex(tm: float) -> void:
	var c = crusher
	draw_circle(c, CRUSHER_R + 26, Color(0.2, 0.6, 1.0, 0.06))
	draw_circle(c, CRUSHER_R, Color(0.02, 0.04, 0.1))
	for arm in 5:
		var pts = PackedVector2Array()
		for i in 18:
			var f = i / 17.0
			var a = tm * 2.4 + arm * TAU / 5.0 + f * 3.2
			pts.append(c + Vector2(cos(a), sin(a)) * CRUSHER_R * (1.0 - f * 0.92))
		draw_polyline(pts, Color(0.35, 0.85, 1.0, 0.55), 3.0)
	draw_circle(c, 10, Color(0.6, 0.95, 1.0, 0.9))
	var pulse = 0.5 + 0.5 * sin(tm * 4.0)
	draw_arc(c, CRUSHER_R, 0, TAU, 48, Color(0.4, 0.9, 1.0, 0.6 + 0.3 * pulse), 3.0)
	draw_arc(c, CRUSHER_R + 8 + pulse * 4, 0, TAU, 48, Color(0.4, 0.9, 1.0, 0.18), 2.0)
	draw_string(ThemeDB.fallback_font, c + Vector2(-50, CRUSHER_R + 26), "DROP HERE", HORIZONTAL_ALIGNMENT_CENTER, 100, 12, Color(0.5, 0.9, 1.0, 0.6))

func _draw_item(it: Dictionary, tm: float) -> void:
	var p: Vector2 = it["p"]
	var k = it["kind"]
	var sc = 1.0
	if it["state"] == "sink":
		sc = 1.0 - clamp(it["sink"], 0.0, 1.0) * 0.8
	draw_set_transform(p, it["rot"], Vector2(sc, sc))
	var steel = Color(0.72, 0.76, 0.82)
	var dark = Color(0.35, 0.38, 0.45)
	match k:
		"bolt":
			draw_rect(Rect2(-3, -2, 16, 5), dark)
			for i in 4:
				draw_line(Vector2(1 + i * 3.5, -2), Vector2(2.5 + i * 3.5, 3), steel, 1.0)
			_hex(Vector2(-6, 0), 6.5, steel, dark)
		"nut":
			_hex(Vector2.ZERO, 9.0, steel, dark)
			draw_circle(Vector2.ZERO, 3.6, Color(0.05, 0.07, 0.11))
		"gear":
			for i in 8:
				var a = i * TAU / 8.0
				draw_rect(Rect2(Vector2(cos(a), sin(a)) * 11.5 - Vector2(3, 3), Vector2(6, 6)), dark)
			draw_circle(Vector2.ZERO, 11.0, Color(0.6, 0.64, 0.7))
			draw_circle(Vector2.ZERO, 7.5, steel)
			draw_circle(Vector2.ZERO, 3.0, Color(0.05, 0.07, 0.11))
		"coin":
			draw_set_transform(p, 0.0, Vector2(sc, sc))
			draw_circle(Vector2.ZERO, 14, Color(1.0, 0.8, 0.0, 0.16))
			draw_circle(Vector2.ZERO, 10.5, Color(1.0, 0.75, 0.0))
			draw_circle(Vector2.ZERO, 7.8, Color(1.0, 0.88, 0.3))
			draw_rect(Rect2(-1.5, -5.5, 3, 11), Color(0.85, 0.55, 0.0))
		"gold":
			draw_circle(Vector2.ZERO, 16, Color(1.0, 0.85, 0.2, 0.18 + 0.1 * sin(tm * 6.0)))
			draw_rect(Rect2(-3, -2.5, 18, 5), Color(0.85, 0.6, 0.1))
			_hex(Vector2(-6, 0), 7.5, Color(1.0, 0.85, 0.3), Color(0.75, 0.5, 0.05))
			draw_circle(Vector2(9, -9), 2.0, Color(1, 1, 0.9, 0.5 + 0.5 * sin(tm * 9.0)))
		"clock":
			draw_set_transform(p, 0.0, Vector2(sc, sc))
			draw_circle(Vector2.ZERO, 12, Color(0.3, 0.95, 0.9))
			draw_circle(Vector2.ZERO, 9.5, Color(0.92, 1.0, 1.0))
			draw_line(Vector2.ZERO, Vector2(0, -7), Color(0.1, 0.2, 0.25), 2.0)
			draw_line(Vector2.ZERO, Vector2(5, 2), Color(0.1, 0.2, 0.25), 2.0)
			draw_rect(Rect2(-3, -16, 6, 4), Color(0.3, 0.95, 0.9))
		"bomb":
			draw_set_transform(p, 0.0, Vector2(sc, sc))
			var lit = it["fuse"] > 0.0
			if lit:
				var rate = 4.0 + (FUSE - it["fuse"]) * 7.0
				var on = int(tm * rate) % 2 == 0
				draw_circle(Vector2.ZERO, 20, Color(1.0, 0.2, 0.1, 0.25 if on else 0.08))
			draw_circle(Vector2.ZERO, 13, Color(0.1, 0.1, 0.13))
			draw_circle(Vector2(-4, -4), 4, Color(0.4, 0.4, 0.5, 0.6))
			draw_rect(Rect2(-3.5, -17, 7, 5), Color(0.35, 0.35, 0.4))
			draw_line(Vector2(0, -17), Vector2(5, -22), Color(0.8, 0.7, 0.5), 2.0)
			var light = Color(1.0, 0.15, 0.1) if lit and int(tm * 10) % 2 == 0 else Color(0.5, 0.1, 0.1)
			draw_circle(Vector2(0, 2), 3.5, light)
			if lit:
				draw_circle(Vector2(5, -22), 2.5 + randf() * 1.5, Color(1.0, 0.85, 0.3))
				draw_string(ThemeDB.fallback_font, Vector2(-6, 30), "%.1f" % it["fuse"], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.5, 0.4))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _hex(c: Vector2, r: float, fill: Color, edge: Color) -> void:
	var pts = PackedVector2Array()
	for i in 6:
		var a = i * TAU / 6.0
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	draw_colored_polygon(pts, fill)
	pts.append(pts[0])
	draw_polyline(pts, edge, 1.5)
