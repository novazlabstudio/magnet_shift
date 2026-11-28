extends CanvasLayer

var overlay: ColorRect
var is_transitioning: bool = false
var _started_ms: int = 0
var _faded: bool = false   # yeni sahne fade_in() çağırdı mı

func _ready():
	layer = 100  # Her şeyin üstünde (ARCADE arayüzü 10, bildirimler 30)
	overlay = ColorRect.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.color = Color(0, 0, 0, 0)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(overlay)

func flash_and_load(scene_path: String):
	# Takılı kalmış bir geçiş (ör. yeni sahne hata verdi) butonları sonsuza dek kilitlemesin
	if is_transitioning and Time.get_ticks_msec() - _started_ms < 3000:
		return
	is_transitioning = true
	_started_ms = Time.get_ticks_msec()
	_faded = false

	# Flash beyaz → siyah → sahne yükle → siyahtan aç
	var tween = create_tween()
	# Önce beyaz flash
	tween.tween_property(overlay, "color", Color(1, 1, 1, 0.9), 0.12)
	tween.tween_property(overlay, "color", Color(0, 0, 0, 1.0), 0.25)
	tween.tween_callback(func():
		get_tree().change_scene_to_file(scene_path)
		_ensure_fade_in()
	)

# Yeni sahne kendisi fade_in() çağırmazsa (menü, ARCADE sahneleri) siyah perde ekranda kalıyor ve
# is_transitioning true kaldığı için sonraki tüm geçişler (MENU, PLAY AGAIN...) yok sayılıyordu. Güvenlik ağı:
func _ensure_fade_in() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if not _faded:
		fade_in()

func fade_in():
	# Yeni sahne yüklenince siyahtan açılır
	_faded = true
	overlay.color = Color(0, 0, 0, 1.0)
	var tween = create_tween()
	tween.tween_property(overlay, "color", Color(0, 0, 0, 0), 0.4)
	tween.tween_callback(func():
		is_transitioning = false
	)

func flash_death():
	# Ölünce kırmızı flash
	var tween = create_tween()
	tween.tween_property(overlay, "color", Color(0.8, 0.0, 0.0, 0.5), 0.08)
	tween.tween_property(overlay, "color", Color(0, 0, 0, 0), 0.3)

func flash_color(col: Color):
	# Kısa renkli parlama (ölüm/çıkış anları); sahne geçişi sürüyorsa karışmasın
	if is_transitioning:
		return
	var tween = create_tween()
	tween.tween_property(overlay, "color", col, 0.05)
	tween.tween_property(overlay, "color", Color(col.r, col.g, col.b, 0), 0.35)
