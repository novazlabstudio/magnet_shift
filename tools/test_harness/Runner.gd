extends Node
# Test sürücüsü (yalnızca test kopyasında autoload). MS_SCENARIO ortam değişkenine göre ekran görüntüsü alır.
var shots := OS.get_environment("MS_SHOTS")
var scen := OS.get_environment("MS_SCENARIO")

func _ready() -> void:
	if scen == "":
		return
	# Test dili: varsayılan İngilizce (Mac'in diline göre değişmesin); MS_LANG=tr ile Türkçe
	var lang = OS.get_environment("MS_LANG")
	Progress.data["lang"] = lang if lang != "" else "en"
	Lang.set_language(Progress.data["lang"])
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("_run")

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img = get_viewport().get_texture().get_image()
	img.save_png(shots + "/" + name + ".png")
	print("[SHOT] ", name)

func wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout

func seed_save(max_level: int, wallet: int, daily_avail: bool) -> void:
	var f = FileAccess.open("user://max_level.dat", FileAccess.WRITE); f.store_8(max_level); f.close()
	f = FileAccess.open("user://onboarding_done.dat", FileAccess.WRITE); f.store_8(1); f.close()
	f = FileAccess.open("user://tutorial_done.dat", FileAccess.WRITE); f.store_8(1); f.close()
	Progress.data["wallet"] = wallet
	Progress.data["wallet_init"] = true
	Progress.data["streak"] = 3
	Progress.data["last_day"] = Time.get_date_string_from_system()
	if daily_avail:
		Progress.data["daily_claim_last"] = Progress._day_offset(Time.get_date_string_from_system(), -1)
		Progress.data["daily_claim_day"] = 2
	else:
		Progress.data["daily_claim_last"] = Time.get_date_string_from_system()
		Progress.data["daily_claim_day"] = 3
	Progress._save()

func tap(pos: Vector2) -> void:
	var e = InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = pos; e.global_position = pos; e.pressed = true
	Input.parse_input_event(e)
	await wait(0.08)
	var r = e.duplicate(); r.pressed = false
	Input.parse_input_event(r)
	await wait(0.05)

func drag(a: Vector2, b: Vector2) -> void:
	var e = InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = a; e.global_position = a; e.pressed = true
	Input.parse_input_event(e)
	for i in 10:
		await wait(0.02)
		var m = InputEventMouseMotion.new()
		var p = a.lerp(b, (i + 1) / 10.0)
		m.position = p; m.global_position = p; m.button_mask = MOUSE_BUTTON_MASK_LEFT
		Input.parse_input_event(m)
	var r = e.duplicate(); r.pressed = false; r.position = b; r.global_position = b
	Input.parse_input_event(r)

# Görünür bir butonu yazısına göre bulup ORTASINA gerçek dokunuş gönderir (butonu doğrudan tetiklemez)
func _find_button(n: Node, text: String) -> Button:
	for c in n.get_children():
		var r = _find_button(c, text)
		if r:
			return r
	if n is Button and n.is_visible_in_tree() and not n.disabled and n.text.contains(text):
		return n
	return null

func _blockers(n: Node, p: Vector2, out: Array) -> void:
	if n is Control and n.is_visible_in_tree() and n.mouse_filter != Control.MOUSE_FILTER_IGNORE and n.get_global_rect().has_point(p):
		out.append("%s(%s,%s)" % [n.name, n.get_class(), n.mouse_filter])
	for c in n.get_children():
		_blockers(c, p, out)

func tap_button(text: String) -> bool:
	var b = _find_button(get_tree().root, text)
	if b == null:
		print("DBG button not found: ", text)
		return false
	var hit = {"n": 0}
	var cb = func(): hit["n"] += 1
	b.pressed.connect(cb)
	var pos = b.get_global_rect().get_center()
	await tap(pos)
	await wait(0.05)
	if is_instance_valid(b):
		b.pressed.disconnect(cb)
	if hit["n"] == 0:
		var bl = []
		_blockers(get_tree().root, pos, bl)
		print("DBG tap on '", text, "' at ", pos, " NOT pressed; controls there: ", bl)
	return true

func tap_node(node_name: String) -> void:
	var n = get_tree().root.find_child(node_name, true, false)
	if n == null:
		print("DBG node not found: ", node_name)
		return
	var hit = {"n": 0}
	var cb = func(): hit["n"] += 1
	if n is BaseButton:
		n.pressed.connect(cb)
	var pos = n.get_global_rect().get_center()
	await tap(pos)
	await wait(0.05)
	if is_instance_valid(n) and n is BaseButton:
		n.pressed.disconnect(cb)
		if hit["n"] == 0:
			var bl = []
			_blockers(get_tree().root, pos, bl)
			print("DBG tap_node '", node_name, "' NOT pressed at ", pos, " disabled=", n.disabled, " controls: ", bl)

# ── Tanıtım videosu kaplaması (yalnızca test kopyası; oyunda yok) ──
var _vid: CanvasLayer
func video_overlay() -> void:
	_vid = CanvasLayer.new()
	_vid.layer = 60
	get_tree().root.add_child(_vid)
	var vh = get_viewport().get_visible_rect().size.y
	# açılış başlığı (ortada, 1,6 sn)
	var t = Control.new()
	t.name = "Intro"
	t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vid.add_child(t)
	var l1 = _vlabel(t, "MAGNET", Vector2(0, vh * 0.30), 64, Color(0.55, 0.95, 1.0), 6)
	l1.add_theme_color_override("font_shadow_color", Color(0.0, 0.55, 1.0, 0.95))
	l1.add_theme_constant_override("shadow_outline_size", 18)
	var l2 = _vlabel(t, "SHIFT", Vector2(0, vh * 0.30 + 70), 64, Color(1, 1, 1), 16)
	l2.add_theme_color_override("font_shadow_color", Color(0.85, 0.3, 1.0, 0.9))
	l2.add_theme_constant_override("shadow_outline_size", 18)
	var l3 = _vlabel(t, "🌀 MAGNET VORTEX", Vector2(0, vh * 0.30 + 156), 22, Color(1.0, 0.85, 0.3), 4)
	for l in [l1, l2, l3]:
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0.1, 1))
		l.add_theme_constant_override("outline_size", 8)
	t.pivot_offset = Vector2(240, vh * 0.4)
	t.scale = Vector2(1.25, 1.25)
	var tw = t.create_tween()
	tw.tween_property(t, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(1.1)
	tw.tween_property(t, "modulate:a", 0.0, 0.3)
	# kalıcı küçük etiket (üstte, Shorts butonlarından uzak)
	var pill = Label.new()
	pill.name = "Pill"
	pill.text = "MAGNET SHIFT  ·  on Google Play"
	pill.position = Vector2(80, 74)
	pill.size = Vector2(320, 26)
	pill.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pill.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pill.add_theme_font_override("font", UIFont.title(2))
	pill.add_theme_font_size_override("font_size", 12)
	pill.add_theme_color_override("font_color", Color(1, 1, 1))
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.05, 0.15, 0.75)
	sb.border_color = Color(0.4, 0.9, 1.0, 0.8)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(13)
	pill.add_theme_stylebox_override("normal", sb)
	pill.modulate.a = 0.0
	_vid.add_child(pill)
	pill.create_tween().tween_property(pill, "modulate:a", 1.0, 0.3).set_delay(1.6)

func video_end_card() -> void:
	var vh = get_viewport().get_visible_rect().size.y
	var c = ColorRect.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.color = Color(0.02, 0.02, 0.08, 0.0)
	_vid.add_child(c)
	c.create_tween().tween_property(c, "color:a", 0.9, 0.35)
	var icon = TextureRect.new()
	icon.texture = load("res://icons/icon_512.png")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.size = Vector2(190, 190)
	icon.position = Vector2(145, vh * 0.2)
	icon.pivot_offset = Vector2(95, 95)
	icon.scale = Vector2(0.3, 0.3)
	c.add_child(icon)
	icon.create_tween().tween_property(icon, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var y = vh * 0.2 + 210
	var a = _vlabel(c, "MAGNET SHIFT", Vector2(0, y), 44, Color(0.6, 0.95, 1.0), 4)
	a.add_theme_color_override("font_shadow_color", Color(0.0, 0.55, 1.0, 0.9))
	a.add_theme_constant_override("shadow_outline_size", 14)
	_vlabel(c, "FREE on Google Play", Vector2(0, y + 64), 22, Color(1, 1, 1), 2)
	var s2 = _vlabel(c, "▶ Search \"Magnet Shift\"", Vector2(0, y + 112), 20, Color(1.0, 0.85, 0.3), 2)
	var tw = s2.create_tween().set_loops()
	tw.tween_property(s2, "modulate:a", 0.45, 0.4)
	tw.tween_property(s2, "modulate:a", 1.0, 0.4)
	_vlabel(c, "⚡ Polarity Dash  ·  🌀 Magnet Vortex  ·  50 levels", Vector2(0, y + 160), 12, Color(0.75, 0.8, 1.0), 1)

func _vlabel(parent: Control, text: String, pos: Vector2, fs: int, col: Color, sp: int) -> Label:
	var l = Label.new()
	l.text = text
	l.position = pos
	l.size = Vector2(480, fs + 16)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", UIFont.title(sp))
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	parent.add_child(l)
	return l

func gm() -> Node:
	return get_tree().current_scene

# ── Otopilot: eğitimdeki hedef seçimiyle mıknatıstan mıknatısa uçar ──
var bot_on := false
var _bot_target: Node2D = null
var _bot_hold := 0.0
var _bot_drop := 0.0
func _clear_path(g, a: Vector2, b: Vector2) -> bool:
	var space = g.get_world_2d().direct_space_state
	var q = PhysicsRayQueryParameters2D.create(a, b)
	q.collision_mask = 0xFFFFFFFF
	q.exclude = [g.player.get_rid()]
	q.collide_with_areas = false
	var ex = [g.player.get_rid()]
	for i in 8:
		q.exclude = ex
		var h = space.intersect_ray(q)
		if h.is_empty():
			break
		if h["collider"].is_in_group("guard"):
			return false
		ex.append(h["rid"])
	# Alanlar: lazerler engel, coin'ler değil
	q.collide_with_bodies = false
	q.collide_with_areas = true
	var excl = [g.player.get_rid()]
	for i in 6:
		q.exclude = excl
		var hit = space.intersect_ray(q)
		if hit.is_empty():
			return true
		var c = hit["collider"]
		if c.is_in_group("laser"):
			return false
		excl.append(hit["rid"])
	return true

var _bot_t := 0.0
var _bot_best_y := INF
var _bot_stuck := 0.0
var _bot_black := {}
# Polarity Dash otopilotu: önündeki ilk kısıtlamaya göre kutup seçer (blok → öbür ray, kapı → kapının rengi)
var dash_bot := false
var dash_bot_err := 0.0   # >0: ara sıra yanlış karar (ölüm ekranını görmek için)
func _process(_delta: float) -> void:
	if not dash_bot:
		return
	var g = gm()
	if g == null or not ("pol" in g) or not g.alive or not g.started:
		return
	var want = 0
	for o in g.obstacles:
		if o["x"] + o["w"] < g.dist - 10:
			continue
		if o["x"] > g.dist + g.speed * 0.75:
			break
		if o["kind"] == "gate":
			want = int(o["c"])
		elif o["kind"] == "spike":
			want = -int(o["c"])
		else:
			continue
		break
	if dash_bot_err > 0 and randf() < dash_bot_err * _delta:
		want = -g.pol
	if want != 0 and want != g.pol:
		g.flip()

# Magnet Vortex otopilotu: bombasız en yakın hurdaya git, yük 7+ olunca girdaba; bomba yapışırsa bırak
var vortex_bot := false
var _vb := {"release": 0.0, "load": 7}
func _vortex_bot(delta: float) -> void:
	var g = gm()
	if g == null or not ("crusher" in g) or g.over or not g.started:
		return
	if _vb["release"] > 0.0:
		_vb["release"] -= delta
		g.touching = false
		return
	var load_n = g._load()
	for it in g.items:
		if it["state"] == "stuck" and it["kind"] == "bomb":
			_vb["release"] = 0.25
			g._release()
			return
	g.touching = true
	var target: Vector2
	if load_n >= int(_vb["load"]) or (load_n > 0 and g.time_left < 4.0):
		target = g.crusher
	else:
		var bestd = 1e9
		target = g.mpos
		for it in g.items:
			if it["state"] != "free" or it["kind"] == "bomb":
				continue
			var near_bomb = false
			for b in g.items:
				if b["kind"] == "bomb" and b["state"] == "free" and b["p"].distance_to(it["p"]) < 120:
					near_bomb = true
			var d = it["p"].distance_to(g.mpos) + (400.0 if near_bomb else 0.0)
			if d < bestd:
				bestd = d
				target = it["p"]
	g.finger = target - g.FINGER_OFFSET

func _physics_process(delta: float) -> void:
	if vortex_bot:
		_vortex_bot(delta)
	if not bot_on:
		return
	var g = gm()
	if g == null or not ("player" in g) or g.player == null or not is_instance_valid(g.player):
		return
	var p = g.player
	if g.tap_hint:
		g.tap_hint.visible = false
	if p.is_dead or not g.level_active:
		_bot_target = null
		return
	if g._t_start_ms < 0:
		g._t_start_ms = Time.get_ticks_msec()
	var exit_m = g._exit_magnet()
	var pp = p.global_position
	# Kapı görünür ve yakınsa: kapının üstündeki mıknatısa git, oraya varınca bırak
	if _bot_target == exit_m and pp.distance_to(exit_m.global_position) < 60.0:
		g._deactivate_all_magnets()
		_bot_drop += delta
		if _bot_drop > 1.0:
			_bot_drop = 0.0
			_bot_target = null
		return
	_bot_t += delta
	if pp.y < _bot_best_y - 15.0:
		_bot_best_y = pp.y
		_bot_stuck = 0.0
	else:
		_bot_stuck += delta
	var reached = _bot_target != null and is_instance_valid(_bot_target) and pp.distance_to(_bot_target.global_position) < 50.0
	if _bot_target != null and not reached and _bot_t < 0.25 and _bot_stuck < 1.4:
		return
	_bot_t = 0.0
	var best = null
	var best_score = INF
	for m in g.magnets:
		if not is_instance_valid(m) or m == _bot_target and not _bot_stuck >= 1.4:
			pass
		if not is_instance_valid(m) or ("kind" in m and m.kind == "repel"):
			continue
		var mp = m.global_position
		var d = pp.distance_to(mp)
		if d < 30.0 or _bot_black.has(m) and _bot_black[m] > Time.get_ticks_msec():
			continue
		if mp.y > pp.y - 20.0 and m != exit_m:
			continue
		if not _clear_path(g, pp, mp):
			continue
		var sc = mp.y + (0.0 if m != exit_m else -400.0)
		if _bot_stuck >= 1.4 and m == _bot_target:
			_bot_black[m] = Time.get_ticks_msec() + 2500
			continue
		if sc < best_score:
			best_score = sc
			best = m
	if best == null:
		# yan duvardaki mıknatıslardan görünür olanı dene
		for m in g.magnets:
			if is_instance_valid(m) and m != _bot_target and _clear_path(g, pp, m.global_position):
				best = m
				break
	if best and best != _bot_target:
		_bot_target = best
		_bot_stuck = 0.0
		_bot_best_y = pp.y
		best.activate(p)
	elif best and reached:
		best.activate(p)

func play_level(path: String, max_t: float) -> void:
	_bot_target = null
	_bot_best_y = INF
	get_tree().change_scene_to_file(path)
	await wait(1.4)
	bot_on = true
	var t = 0.0
	while t < max_t:
		await wait(0.1)
		t += 0.1
		var g = gm()
		if g and ("level_active" in g) and not g.level_active:
			break
	bot_on = false

# Sahte sıralama sunucusu (ekran görüntüleri için; gerçek sunucuya bağlanılmaz)
var fake_named := false
var fake_results := ""
func fake_server(method: String, path: String, body: String) -> Dictionary:
	if path == "/v1/register":
		return {"code": 200, "data": {"token": "t".repeat(64), "name": "Player-48213", "custom": false}}
	if path == "/v1/name":
		var n = JSON.parse_string(body)["name"]
		if n.to_lower().contains("taken"):
			return {"code": 409, "data": {"error": "taken"}}
		return {"code": 200, "data": {"name": n, "custom": true}}
	if path == "/v1/results":
		var y = Time.get_date_string_from_unix_time(int(Time.get_unix_time_from_system()) + 3 * 3600 - 86400)
		if fake_results == "win":
			return {"code": 200, "data": {"upto": "2026-11-30T21:00:00Z", "results": [
				{"board": "dash", "period": "day", "key": y, "rank": 2, "total": 14, "value": 1204, "coins": 25, "medal": "silver"},
				{"board": "campaign", "period": "day", "key": y, "rank": 7, "total": 31, "value": 2140, "coins": 0},
				{"board": "vortex", "period": "week", "key": "2026-W48", "rank": 1, "total": 40, "value": 8420, "coins": 120, "medal": "gold"},
				{"board": "vortex", "period": "day", "key": y, "rank": 5, "total": 12, "value": 3310, "coins": 0}]}}
		if fake_results == "lose":
			return {"code": 200, "data": {"upto": "2026-11-30T21:00:00Z", "results": [
				{"board": "campaign", "period": "day", "key": y, "rank": 12, "total": 31, "value": 1450, "coins": 0},
				{"board": "dash", "period": "day", "key": y, "rank": 6, "total": 14, "value": 420, "coins": 0}]}}
		return {"code": 200, "data": {"upto": "", "results": []}}
	if path == "/v1/results/ack":
		print("DBG results ack ", body)
		return {"code": 200, "data": {"ok": true}}
	if path.begins_with("/v1/rewards"):
		return {"code": 200, "data": {"rewards": [], "badges": {"g": 2, "s": 1, "b": 3}}}
	if path.begins_with("/v1/scores"):
		return {"code": 200, "data": {"status": "counted"}}
	if path.begins_with("/v1/board"):
		var b = path.get_slice("board=", 1).get_slice("&", 0)
		var names = ["NeonFox", "Mıknatıs Kral", "ZapQueen", "Polaris_77", "Ferro Fan", "Kenji", "Lucía", "MagnetMax", "Ayşe", "SkyRunner", "Bolt", "Tomasz"]
		var vals = {"campaign": [9420, 8310, 7700, 6950, 6100, 5480, 4920, 4100, 3350, 2600, 1900, 1250],
			"endless": [41, 37, 33, 30, 28, 25, 22, 20, 18, 15, 12, 9], "dash": [2410, 2150, 1890, 1702, 1530, 1388, 1204, 990, 870, 640, 510, 333],
			"vortex": [8420, 7710, 6980, 6100, 5540, 4980, 4420, 3900, 3310, 2770, 2200, 1650], "daily": [21340, 23110, 24980, 26200, 27950, 29400, 31020, 33800, 36100, 39990, 44210, 51800]}
		var e = []
		for i in 12:
			e.append({"rank": i + 1, "name": names[i], "value": vals[b][i], "hero": i % 7, "badges": {"g": max(0, 3 - i), "s": i % 3, "b": i % 2}, "me": false})
		var me = {"rank": 27, "name": Online.player_name(), "value": vals[b][11] / 2, "hero": 0, "badges": {"g": 2, "s": 1, "b": 3}, "me": true}
		return {"code": 200, "data": {"board": b, "ends_in": 5 * 3600 + 720, "entries": e, "me": me, "total": 140, "asc": b == "daily",
			"rewards": [40, 25, 15], "prev": [{"rank": 1, "name": "NeonFox"}, {"rank": 2, "name": "Kenji"}, {"rank": 3, "name": "Ayşe"}]}}
	return {"code": 404, "data": {}}

func _run() -> void:
	await wait(0.3)
	match scen:
		"tour":
			# Dil kontrolü için ekran turu (MS_LANG=tr ile Türkçe taşma kontrolü)
			var L = Progress.data["lang"]
			seed_save(12, 520, true)
			Progress.data["lang"] = L
			Online.configure_for_test("https://fake", "k".repeat(32), fake_server)
			Online._kick()
			fake_results = "win"
			get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
			await wait(1.2)
			await shot("t01_daily_reward")
			await tap_button(Lang.t("CLAIM %d").split(" ")[0])
			await wait(2.6)
			await shot("t02_results")
			await tap_button(Lang.t("✔ AWESOME!").substr(2))
			await wait(0.4)
			await shot("t03_menu")
			for step in ["settings", "shop", "awards", "board", "hero"]:
				get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
				await wait(0.7)
				var ui = gm().get_node("UI")
				var dr = ui.get_node_or_null("DailyReward")
				if dr:
					dr.queue_free()
				match step:
					"settings": gm()._show_settings(ui)
					"shop": gm()._show_shop(ui)
					"awards": gm()._show_awards(ui)
					"board":
						var bd = OnlineBoard.open(ui)
						await wait(0.4)
						for c in bd.get_children():
							if c is NameDialog:
								c._close(false)
					"hero": gm()._show_ad_unlock(ui, HeroManager.BLAZE_ID, Color(1.0, 0.45, 0.05))
				await wait(0.7)
				await shot("t04_" + step)
			# oyun içi
			get_tree().change_scene_to_file("res://scenes/Level7.tscn")
			await wait(2.0)
			await shot("t09_level")
			gm()._on_level_complete()
			await wait(1.5)
			await shot("t10_level_complete")
			get_tree().change_scene_to_file("res://scenes/Level8.tscn")
			await wait(1.5)
			gm().lives = 1
			gm().player.die("laser")
			await wait(3.0)
			await shot("t11_game_over")
			Progress.data["howto_seen"] = {}
			get_tree().change_scene_to_file("res://scenes/PolarityDash.tscn")
			await wait(1.0)
			await shot("t12_dash_howto")
			await tap(Vector2(240, 700))
			await wait(0.6)
			gm()._die()
			await wait(2.0)
			await shot("t13_dash_over")
			get_tree().change_scene_to_file("res://scenes/MagnetVortex.tscn")
			await wait(1.0)
			await shot("t14_vortex_howto")
			await tap(Vector2(240, 600))
			await wait(0.4)
			await tap_button("II")
			await wait(0.4)
			await shot("t15_vortex_pause")
			await tap_button("II") if false else gm().hud.toggle_pause()
			await wait(0.3)
			gm().time_left = 0.2
			await wait(1.8)
			await shot("t16_vortex_over")
			get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
			await wait(0.6)
			gm()._show_level_select(gm().get_node("UI"))
			await wait(0.5)
			await shot("t17_levels")
		"vortex_short":
			# 15 sn dikey tanıtım: Magnet Vortex oynanışı + başlık + kapanış kartı (Movie Maker ile kaydedilir)
			seed_save(12, 100, false)
			Progress.data["howto_seen"] = {"dash": 9, "vortex": 9}
			Progress.data["vortex_best"] = 0
			get_tree().change_scene_to_file("res://scenes/MagnetVortex.tscn")
			await wait(0.25)
			gm().hud.hide_intro()
			gm().started = true
			# ilk karede aksiyon: alan dolu, bot kayıt başlamadan 1,5 sn önce oynamaya başlar (video oradan kesilir)
			for i in 18:
				gm()._spawn(true)
			gm().touching = true
			gm().finger = Vector2(240, 420)
			_vb["load"] = 13
			vortex_bot = true
			await wait(1.5)
			print("DBG video start t=", Time.get_ticks_msec())
			video_overlay()
			await wait(11.2)
			print("DBG video end card score=", gm().score)
			video_end_card()
			await wait(3.6)
			print("DBG video done")
		"results":
			for mode in ["win", "lose"]:
				seed_save(12, 520, mode == "win")   # win: önce günlük ödül penceresi açık (sonuç onu bekler)
				fake_results = mode
				Online.configure_for_test("https://fake", "k".repeat(32), fake_server)
				Online._kick()
				get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
				await wait(1.4)
				if mode == "win":
					await shot("80_results_wait_daily")
					await tap_button("CLAIM")
					await wait(1.6)
				await wait(1.2)
				await shot("81_results_" + mode)
				await tap_button("AWESOME" if mode == "win" else "OK")
				await wait(0.4)
		"howto":
			seed_save(3, 80, false)
			get_tree().change_scene_to_file("res://scenes/PolarityDash.tscn")
			await wait(1.2)
			await shot("70_howto_dash_full")
			get_tree().change_scene_to_file("res://scenes/MagnetVortex.tscn")
			await wait(1.4)
			await shot("71_howto_vortex_full")
			# bombalar yakın plan: sönük, yeni yanmış, patlamak üzere
			await tap(Vector2(240, 600))
			var g = gm()
			g.items.clear()
			var specs = [[Vector2(140, 330), -1.0], [Vector2(240, 330), 2.4], [Vector2(340, 330), 0.5]]
			for sp in specs:
				g.items.append({"p": sp[0], "v": Vector2.ZERO, "kind": "bomb", "state": "free", "ang": 0.0, "rad": 0.0, "fuse": sp[1],
					"rot": 0.3, "spin": 0.0, "sink": 0.0, "from": Vector2(), "life": 99.0})
			g.mpos = Vector2(240, 620)
			g.touching = false
			for it in g.items:
				it["v"] = Vector2.ZERO
			await wait(0.15)
			for it in g.items:
				it["v"] = Vector2.ZERO
			await shot("72_bombs")
			get_tree().change_scene_to_file("res://scenes/MagnetVortex.tscn")
			await wait(1.0)
			await tap(Vector2(240, 600))
			await wait(0.3)
			await tap_button("II")
			await wait(0.3)
			await tap_button("HOW TO PLAY")
			await wait(0.8)
			await shot("73_howto_from_pause")
			Progress.data["howto_seen"] = {"dash": 5, "vortex": 5}
			get_tree().paused = false
			get_tree().change_scene_to_file("res://scenes/PolarityDash.tscn")
			await wait(1.0)
			await shot("74_intro_compact")
			await tap_button("HOW TO PLAY")
			await wait(0.6)
			await shot("75_howto_overlay_dash")
			await tap_button("GOT IT")
			await wait(0.3)
			print("DBG after got it started=", gm().started)
			get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
			await wait(0.8)
			await shot("76_menu")
		"flow":
			# Telefondaki gerçek yol: menü → ARCADE → PLAY (dokunuş) → oyun → duraklat → MAIN MENU → reklamla oyna → sonuç → MENU
			seed_save(3, 80, false)
			get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
			await wait(1.8)   # pencere açılırken gelen ilk dokunuş bazen kayboluyor
			await tap_node("Arcade_dash")
			await wait(1.4)
			print("DBG flow scene=", get_tree().current_scene.name, " overlay_a=", LevelTransition.overlay.color.a, " trans=", LevelTransition.is_transitioning)
			await shot("60_flow_dash_loaded")
			await tap(Vector2(240, 700))
			await wait(1.5)
			await shot("61_flow_dash_running")
			await tap_button("II")
			await wait(0.4)
			await shot("62_flow_paused")
			await tap_button("MAIN MENU")
			await wait(1.4)
			print("DBG flow scene=", get_tree().current_scene.name, " overlay_a=", LevelTransition.overlay.color.a, " paused=", get_tree().paused)
			await shot("63_flow_back_menu")
			Progress.data["arcade_free_used"] = 2
			Progress.data["arcade_credits"] = 0
			get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
			await wait(0.8)
			await shot("63b_menu_needs_ad")
			await tap_node("Arcade_vortex")
			await wait(1.6)
			print("DBG flow scene=", get_tree().current_scene.name, " overlay_a=", LevelTransition.overlay.color.a, " credits=", Progress.arcade_credits())
			await shot("64_flow_vortex_after_ad")
			await tap(Vector2(240, 500))
			await wait(0.5)
			gm().time_left = 0.3
			await wait(1.8)
			await shot("65_flow_vortex_result")
			await tap_button("PLAY AGAIN")
			await wait(1.6)
			print("DBG flow again scene=", get_tree().current_scene.name, " overlay_a=", LevelTransition.overlay.color.a, " credits=", Progress.arcade_credits())
			await tap(Vector2(240, 500))
			await wait(0.3)
			gm().time_left = 0.2
			await wait(1.8)
			await tap_button("MENU")
			await wait(1.5)
			print("DBG flow end scene=", get_tree().current_scene.name, " overlay_a=", LevelTransition.overlay.color.a)
			await shot("66_flow_end_menu")
			# Dash: öl → sonuç → PLAY AGAIN (dash hakkı 1 kaldı) → öl → MENU
			await tap_node("Arcade_dash")
			await wait(1.4)
			print("DBG flow credits after 3rd=", Progress.arcade_credits())
			await tap(Vector2(240, 700))
			await wait(0.5)
			gm()._die()
			await wait(2.0)
			await shot("67_flow_dash_over")
			await tap_button("MENU")
			await wait(1.5)
			print("DBG flow dash->menu scene=", get_tree().current_scene.name, " overlay_a=", LevelTransition.overlay.color.a)
		"live":
			# Canlı sunucuya uçtan uca deneme (anahtar, test kopyasına konmayan asıl dosyadan okunur)
			var txt = FileAccess.get_file_as_string(OS.get_environment("MS_KEYS"))
			var base = txt.get_slice("API_BASE := \"", 1).get_slice("\"", 0)
			var key = txt.get_slice("SIGNING_KEY := \"", 1).get_slice("\"", 0)
			Online.configure_for_test(base, key, Callable())
			Online._kick()
			for i in 40:
				if Online.registered():
					break
				await wait(0.25)
			print("DBG live registered=", Online.registered(), " name=", Online.player_name())
			var res = {}
			Online.rename("E2E Tester", func(ok, code): res["rename"] = [ok, code])
			await wait(2.0)
			print("DBG live rename=", res.get("rename"))
			Online.submit("dash", 123, 30.0)
			Online.submit("vortex", 2222, 61.0)
			Online.submit("campaign", 230, 40.0, 3)
			Online.submit("campaign", 180, 35.0, 4)
			for i in 40:
				if (Online.state()["queue"] as Array).is_empty():
					break
				await wait(0.25)
			print("DBG live queue_left=", (Online.state()["queue"] as Array).size())
			for b in ["campaign", "dash", "vortex"]:
				var r2 = {}
				Online.fetch_board(b, "day", func(ok, d): r2["ok"] = ok; r2["d"] = d)
				for i in 40:
					if r2.has("ok"):
						break
					await wait(0.25)
				var me = r2["d"].get("me", {}) if r2.get("ok") else {}
				print("DBG live board ", b, " ok=", r2.get("ok"), " total=", r2["d"].get("total"), " me=", me)
			get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
			await wait(0.8)
			OnlineBoard.open(gm().get_node("UI"), "vortex")
			await wait(2.5)
			await shot("50_live_board")
		"arcade":
			seed_save(3, 80, false)
			get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
			await wait(0.8)
			await shot("40_menu_arcade_buttons")
			# hak kuralı: 2 ücretsiz → reklam = +3 → 3 oyun → reklam ...
			var log = []
			for i in 9:
				var before = [Progress.arcade_free_left(), Progress.arcade_credits()]
				var ads0 = AdManager.shown
				ArcadeKit.start("dash" if i % 2 == 0 else "vortex")
				await wait(1.2)
				log.append("%d:%s ad=%d -> free=%d cr=%d" % [i + 1, str(before), AdManager.shown - ads0, Progress.arcade_free_left(), Progress.arcade_credits()])
			for l in log:
				print("DBG ", l)
			# gün dönünce: ücretsizler yenilenir, reklam hakları kalır
			Progress.data["arcade_day"] = "2000-01-01"
			print("DBG new day free=", Progress.arcade_free_left(), " credits=", Progress.arcade_credits())
		"vortex":
			seed_save(12, 100, false)
			Progress.data["vortex_best"] = 900
			get_tree().change_scene_to_file("res://scenes/MagnetVortex.tscn")
			await wait(0.8)
			await shot("30_vortex_intro")
			await tap(Vector2(240, 500))
			vortex_bot = true
			await wait(5.0)
			await shot("31_vortex_play")
			await wait(9.0)
			await shot("32_vortex_play2")
			for i in 120:
				if gm().over:
					break
				await wait(0.5)
			vortex_bot = false
			await wait(1.2)
			await shot("33_vortex_result")
			print("DBG vortex score=", gm().score, " coins=", gm().coins, " biggest=", gm().biggest, " played=", gm().played)
		"dash":
			seed_save(12, 100, false)
			Progress.data["trail"] = "neon"; Progress.data["trails"] = ["none", "neon"]
			Progress.data["dash_best"] = 140
			get_tree().change_scene_to_file("res://scenes/PolarityDash.tscn")
			await wait(0.8)
			await shot("20_dash_intro")
			await tap(Vector2(240, 700))
			dash_bot = true
			await wait(3.5)
			await shot("21_dash_run")
			await wait(5.0)
			await shot("22_dash_run2")
			await wait(6.0)
			await shot("23_dash_run3")
			print("DBG dash m=", int(gm().dist / 40.0), " coins=", gm().coins, " alive=", gm().alive)
			dash_bot_err = 1.0
			for i in 60:
				if gm().over:
					break
				await wait(0.5)
			await wait(0.6)
			await shot("24_dash_result")
			print("DBG dash over m=", int(gm().dist / 40.0), " wallet=", Progress.wallet(), " best=", Progress.arcade_best("dash"))
		"board":
			seed_save(12, 520, false)
			Online.configure_for_test("https://fake", "k".repeat(32), fake_server)
			Online._kick()
			get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
			await wait(0.6)
			var ui = gm().get_node("UI")
			var bd = OnlineBoard.open(ui)
			await wait(0.6)
			await shot("10_board_welcome")
			var dlg = bd.get_children().filter(func(c): return c is NameDialog)
			if dlg.size() > 0:
				dlg[0]._edit.text = "taken name"
				dlg[0]._on_save()
				await wait(0.3)
				await shot("11_name_taken")
				dlg[0]._edit.text = "Doğan"
				dlg[0]._on_save()
			await wait(0.4)
			await shot("12_board_campaign_day")
			await tap_button("WEEK")
			await wait(0.4)
			await shot("13_board_campaign_week")
			await tap_button("DASH")
			await wait(0.4)
			await shot("14_board_dash_week")
			await tap_button("VORTEX")
			await tap_button("SEASON")
			await wait(0.4)
			await shot("15_board_vortex_season")
			bd.queue_free()
			await wait(0.2)
			await tap(Vector2(326, 42))   # üst çubukta ⚙ SETTINGS
			await wait(0.5)
			await shot("16_settings")
			await tap_button("CHANGE NAME")
			await wait(0.8)
			await shot("17_settings_rename")
		"menu":
			seed_save(12, 520, true)
			get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
			await wait(0.3)
			await shot("01_menu")
			await wait(1.0)
			await shot("02_daily_popup")
			var ui = gm().get_node("UI")
			ui.get_node("DailyReward").queue_free()
			gm()._show_shop(ui)
			await wait(1.2)
			await shot("03_shop")
		"menu_new":
			get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
			await wait(1.5)
			await shot("04_menu_newplayer")
		"endless":
			seed_save(12, 100, false)
			Progress.data["magnets_seen"] = []
			Progress.data["trail"] = "rainbow"; Progress.data["trails"] = ["none", "rainbow"]
			RunMode.start_endless()
			RunMode.stage = int(OS.get_environment("MS_STAGE") if OS.get_environment("MS_STAGE") != "" else "6")
			await wait(2.6)
			await shot("05_endless_stage")
			var p = gm().player
			# oyuncuyu bir mıknatısa çektir: iz görünsün
			var mags = gm().magnets
			mags.sort_custom(func(a, b): return a.global_position.distance_to(p.global_position) < b.global_position.distance_to(p.global_position))
			mags[1].activate(p)
			await wait(0.6)
			await shot("06_endless_trail")
			gm()._on_level_complete()
			await wait(0.8)
			await shot("07_endless_clear")
		"magnets":
			seed_save(20, 100, false)
			Progress.data["guards_seen"] = [0,1,2,3,4,5,6,7,8,9]
			Progress.data["magnets_seen"] = []
			RunMode.start_endless()
			RunMode.stage = 9
			await wait(2.4)
			await shot("14_magnet_card")
			var g = gm()
			var rep = null
			var mov = null
			for m in g.magnets:
				if m.kind == "repel" and rep == null: rep = m
				if m.move_dx != 0.0 and mov == null: mov = m
			print("DBG repel ", rep != null, " mover ", mov != null, " count ", g.magnets.size())
			if rep:
				var p = g.player
				p.global_position = rep.global_position + Vector2(-40, 70)
				p.linear_velocity = Vector2.ZERO
				await wait(0.1)
				var y0 = p.global_position.y
				rep.activate(p)
				await wait(0.5)
				print("DBG repel moved dy ", p.global_position.y - y0, " dx ", p.global_position.x - rep.global_position.x)
				await shot("15_repel_active")
				rep.deactivate()
			if mov:
				var x0 = mov.position.x
				await wait(1.2)
				print("DBG mover dx ", mov.position.x - x0)
				g.player.global_position = mov.global_position + Vector2(0, 120)
				await wait(0.3)
				await shot("16_mover")
		"smoke":
			seed_save(50, 100, false)
			for i in range(1, 51):
				get_tree().change_scene_to_file("res://scenes/Level%d.tscn" % i)
				await wait(0.25)
				var g = gm()
				if g == null or g.player == null:
					print("DBG FAIL level ", i)
			print("DBG campaign ok")
			for k in range(1, 31):
				RunMode.mode = "endless"
				RunMode.stage = k
				get_tree().change_scene_to_file(RunMode.ENDLESS_SCENE)
				await wait(0.25)
				var g = gm()
				var nrep = 0
				var nmov = 0
				for m in g.magnets:
					if m.kind == "repel": nrep += 1
					if m.move_dx != 0.0: nmov += 1
				print("DBG stage %d base %d magnets %d repel %d mover %d" % [k, g.level_number, g.magnets.size(), nrep, nmov])
			RunMode.mode = "daily"
			get_tree().change_scene_to_file(RunMode.ENDLESS_SCENE)
			await wait(0.3)
			print("DBG daily base ", gm().level_number)
		"bot1":
			seed_save(50, 300, false)
			_bot_target = null
			get_tree().change_scene_to_file("res://scenes/Level2.tscn")
			await wait(1.4)
			bot_on = true
			for k in 6:
				await wait(1.5)
				var g = gm()
				print("DBG t=%.1f pos=%s target=%s exit=%s" % [1.5*(k+1), g.player.global_position, _bot_target.global_position if _bot_target else null, g.exit_position])
			await shot("20_bot_stuck")
		"store":
			seed_save(50, 640, false)
			Progress.data["trails"] = ["none", "rainbow", "fire", "neon"]; Progress.data["trail"] = "rainbow"
			Progress.data["guards_seen"] = [0,1,2,3,4,5,6,7,8,9]; Progress.data["magnets_seen"] = ["repel", "mover"]
			Progress._save()
			# 1) uçuş: level 12, otopilot
			_bot_target = null
			get_tree().change_scene_to_file("res://scenes/Level12.tscn")
			await wait(1.5)
			bot_on = true
			await wait(1.6)
			await shot("s1_fly")
			await wait(0.9)
			await shot("s1b_fly")
			bot_on = false
			# 2) endless, yeni mıknatıslar
			RunMode.start_endless(); RunMode.stage = 8
			await wait(2.0)
			bot_on = true
			await wait(1.8)
			await shot("s2_endless")
			await wait(1.0)
			await shot("s2b_endless")
			bot_on = false
			RunMode.clear()
			# 3) menü
			get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
			await wait(1.2)
			await shot("s3_menu")
			# 4) mağaza
			gm()._show_shop(gm().get_node("UI"))
			await wait(1.3)
			await shot("s4_shop")
			# 5) günlük ödül
			get_tree().reload_current_scene()
			await wait(0.6)
			Progress.data["daily_claim_last"] = Progress._day_offset(Time.get_date_string_from_system(), -1)
			Progress.data["daily_claim_day"] = 5
			gm()._show_daily_reward(gm().get_node("UI"))
			await wait(0.8)
			await shot("s5_daily")
			# 6) ölüm (zap) anı
			get_tree().change_scene_to_file("res://scenes/Level20.tscn")
			await wait(1.6)
			bot_on = true
			for k in 60:
				await wait(0.1)
				if gm().player.is_dead:
					break
			await wait(0.45)
			await shot("s6_death")
			bot_on = false
			# 7) yıldızlı sonuç
			get_tree().change_scene_to_file("res://scenes/Level2.tscn")
			await wait(1.4)
			bot_on = true
			for k in 120:
				await wait(0.1)
				if not gm().level_active:
					break
			bot_on = false
			await wait(2.0)
			await shot("s7_result")
		"video":
			seed_save(50, 640, false)
			Progress.data["trails"] = ["none", "rainbow", "fire", "neon"]; Progress.data["trail"] = "fire"
			Progress.data["guards_seen"] = [0,1,2,3,4,5,6,7,8,9]; Progress.data["magnets_seen"] = ["repel", "mover"]
			Progress._save()
			get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
			await wait(1.8)
			await play_level("res://scenes/Level2.tscn", 9.0)
			await wait(1.8)
			Progress.data["trail"] = "rainbow"; Progress._save()
			await play_level("res://scenes/Level12.tscn", 4.5)
			await wait(1.4)
			RunMode.start_endless(); RunMode.stage = 7
			await wait(1.9)
			bot_on = true
			await wait(4.0)
			bot_on = false
			RunMode.clear()
			get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
			await wait(0.8)
			gm()._show_shop(gm().get_node("UI"))
			await wait(2.2)
			get_tree().reload_current_scene()
			await wait(2.0)
		"shopbuy":
			seed_save(12, 80, false)
			get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
			await wait(0.8)
			gm()._show_shop(gm().get_node("UI"))
			await wait(0.8)
			await shot("21_shop_top")
			# kartın ORTASINA (önizlemeye) dokun, butona değil
			await tap(Vector2(238, 300))
			await wait(0.4)
			print("DBG first tap armed text=", "ok")
			await tap(Vector2(220, 280))
			await wait(0.4)
			print("DBG after spark taps wallet=", Progress.wallet(), " owns spark=", Progress.owns_trail("spark"), " equipped=", Progress.current_trail())
			await shot("22_shop_bought")
			await tap(Vector2(375, 156))
			await wait(0.6)
			print("DBG after ad wallet=", Progress.wallet())
			# kaydırma hâlâ çalışıyor mu: sürükle
			await drag(Vector2(240, 700), Vector2(240, 300))
			await wait(0.6)
			print("DBG after drag wallet=", Progress.wallet(), " owns=", Progress.data["trails"])
			# kaydırılmış hâlde NEON kartına (orta) iki dokunuş: 30 coin yetmez → satın alınmamalı, uyarı
			await tap(Vector2(388, 200)); await wait(0.3); await tap(Vector2(388, 200)); await wait(0.4)
			print("DBG neon owned=", Progress.owns_trail("neon"), " wallet=", Progress.wallet())
			await shot("23_shop_scrolled")
		"bot":
			seed_save(50, 300, false)
			for lv in [2, 3, 5, 8, 12, 16]:
				await play_level("res://scenes/Level%d.tscn" % lv, 14.0)
				var g = gm()
				print("DBG bot level ", lv, " done=", not g.level_active, " dead=", g.player.is_dead)
		"endless_over":
			seed_save(12, 100, false)
			RunMode.start_endless()
			RunMode.stage = 4
			RunMode.hearts = 1
			await wait(2.0)
			gm().player.die("laser")
			await wait(2.5)
			await shot("08_endless_over")
		"daily":
			seed_save(12, 100, false)
			RunMode.start_daily()
			await wait(2.2)
			await shot("09_daily")
			gm()._t_start_ms = Time.get_ticks_msec() - 2345
			gm()._on_level_complete()
			await wait(0.8)
			await shot("10_daily_clear")
		"result":
			seed_save(12, 100, false)
			get_tree().change_scene_to_file("res://scenes/Level7.tscn")
			await wait(2.0)
			gm().coins_collected = 4
			gm()._t_start_ms = Time.get_ticks_msec() - 1542
			print("DBG before ", gm()._t_start_ms, " now ", Time.get_ticks_msec())
			gm()._on_level_complete()
			print("DBG after ", gm()._elapsed_ms, " paused ", gm()._paused_ms)
			await wait(1.6)
			await shot("11_result_double")
		"skip":
			seed_save(12, 100, false)
			Progress.data["fail_level"] = 9; Progress.data["fail_count"] = 2
			get_tree().change_scene_to_file("res://scenes/Level9.tscn")
			await wait(2.0)
			gm().player.die("guard")
			await wait(2.2)
			await shot("12_result_skip")
		"gameover":
			seed_save(12, 400, false)
			var f = FileAccess.open("user://lives.dat", FileAccess.WRITE); f.store_8(1); f.store_8(0); f.close()
			get_tree().change_scene_to_file("res://scenes/Level8.tscn")
			await wait(2.0)
			gm().player.die("laser")
			await wait(3.0)
			await shot("13_gameover_coins")
	await wait(0.2)
	get_tree().quit()
