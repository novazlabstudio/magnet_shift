class_name ArcadeKit
extends RefCounted

# ARCADE yan modlarının ortak kapısı: oyun hakkı (günde 2 ücretsiz, sonrası ödüllü reklam) ve sahne açma.
#   ArcadeKit.start("dash")   → hak varsa harcar ve sahneyi açar; yoksa reklam gösterir, izlenirse açar.
# Hak sayımı Progress.arcade_* (her mod ayrı, yerel güne göre).

const SCENES := {"dash": "res://scenes/PolarityDash.tscn", "vortex": "res://scenes/MagnetVortex.tscn"}
const TITLES := {"dash": "POLARITY DASH", "vortex": "MAGNET VORTEX"}
const ICONS := {"dash": "⚡", "vortex": "🌀"}
const COLORS := {"dash": Color(1.0, 0.35, 0.4), "vortex": Color(0.3, 0.9, 1.0)}

# Level 1 bitince açılır (max_level.dat 2 ya da üstü)
static func unlocked() -> bool:
	if not FileAccess.file_exists("user://max_level.dat"):
		return false
	var f = FileAccess.open("user://max_level.dat", FileAccess.READ)
	if f == null:
		return false
	var v = f.get_8()
	f.close()
	return v >= 2

static func play_label(mode: String) -> String:
	var left = Progress.arcade_free_left(mode)
	if left > 0:
		return "▶ PLAY  ·  %d FREE" % left
	return "🎬 WATCH AD & PLAY"

static func sub_label(mode: String) -> String:
	var left = Progress.arcade_free_left(mode)
	if left > 0:
		return "%d of %d free plays left today" % [left, Progress.ARCADE_FREE_PER_DAY]
	return "Free plays used up · new ones tomorrow"

# done(started: bool) isteğe bağlı: reklam hazır değilse ya da izlenmezse false
static func start(mode: String, done: Callable = Callable()) -> void:
	if not SCENES.has(mode):
		return
	if Progress.arcade_free_left(mode) > 0:
		Progress.arcade_use(mode, false)
		_go(mode)
		if done.is_valid():
			done.call(true)
		return
	AdManager.show_rewarded_ad(func(earned: bool):
		if earned:
			Progress.arcade_use(mode, true)
			_go(mode)
		if done.is_valid():
			done.call(earned))

static func _go(mode: String) -> void:
	var tree = Engine.get_main_loop() as SceneTree
	if tree:
		tree.paused = false
	RunMode.clear()
	LevelTransition.flash_and_load(SCENES[mode])
