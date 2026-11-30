class_name ArcadeKit
extends RefCounted

# ARCADE yan modlarının ortak kapısı: oyun hakkı ve sahne açma.
#   ArcadeKit.start("dash")   → hak varsa harcar ve sahneyi açar; yoksa reklam gösterir (+3 hak), izlenirse açar.
# Hak sayımı Progress.arcade_* (iki oyun ORTAK: günde 2 ücretsiz + reklam başına 3).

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

static func play_label(_mode: String = "", again: bool = false) -> String:
	var free = Progress.arcade_free_left()
	if free > 0:
		return Lang.t("↻ PLAY AGAIN  ·  %d FREE" if again else "▶ PLAY  ·  %d FREE") % free
	var c = Progress.arcade_credits()
	if c > 0:
		return Lang.t("↻ PLAY AGAIN  ·  %d LEFT" if again else "▶ PLAY  ·  %d LEFT") % c
	return Lang.t("🎬 WATCH AD  ·  +%d PLAYS") % Progress.ARCADE_AD_PLAYS

static func sub_label(_mode: String = "") -> String:
	var free = Progress.arcade_free_left()
	if free > 0:
		return Lang.t("%d free play%s left today · shared by both games") % [free, Lang.plural(free)]
	var c = Progress.arcade_credits()
	if c > 0:
		return Lang.t("%d play%s left · then 1 ad = %d more") % [c, Lang.plural(c), Progress.ARCADE_AD_PLAYS]
	return Lang.t("Watch 1 ad to get %d plays · free plays return tomorrow") % Progress.ARCADE_AD_PLAYS

# Hak varsa harcar ve sahneyi açar; yoksa reklam gösterir: izlenirse +3 hak, biri hemen kullanılır.
# done(started: bool) isteğe bağlı: reklam hazır değilse ya da izlenmezse false
static func start(mode: String, done: Callable = Callable()) -> void:
	if not SCENES.has(mode):
		return
	if Progress.arcade_plays_left() > 0:
		Progress.arcade_use(mode)
		_go(mode)
		if done.is_valid():
			done.call(true)
		return
	AdManager.show_rewarded_ad(func(earned: bool):
		if earned:
			Progress.arcade_grant_ad()
			Progress.arcade_use(mode)
			_go(mode)
		if done.is_valid():
			done.call(earned))

static func _go(mode: String) -> void:
	var tree = Engine.get_main_loop() as SceneTree
	if tree:
		tree.paused = false
	RunMode.clear()
	LevelTransition.flash_and_load(SCENES[mode])
