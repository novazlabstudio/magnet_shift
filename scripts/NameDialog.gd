class_name NameDialog
extends ColorRect

const ScreenUtil = preload("res://scripts/ScreenUtil.gd")

# Oyuncu adı penceresi (çevrimiçi sıralama). welcome = sıralama ilk açıldığında: ücretsiz ad seçimi,
# "KEEP" ile otomatik ad (Player-12345) kalır. Sonraki açılışlar reklamla kazanılan hakla gelir (OnlineBoard).
# Kurallar sunucuda (server/names.go): 3–16 karakter, harf/rakam/boşluk/-/_, uygunsuz ad filtresi, benzersiz.

signal closed(changed: bool)

var welcome := false
var _edit: LineEdit
var _err: Label
var _save: Button
var _done := false

const ERRORS := {
	"invalid": "Use 3–16 letters or numbers.",
	"reserved": "That name is reserved. Try another one.",
	"profane": "Please choose a friendlier name.",
	"taken": "That name is taken. Try another one.",
	"too_soon": "Please wait a minute before changing again.",
	"offline": "No connection. Please try again.",
}

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color(0, 0, 0, 0.8)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var vh = ScreenUtil.viewport_height(self)
	var y0 = vh * 0.5 - 170
	var card = Panel.new()
	card.position = Vector2(30, y0)
	card.size = Vector2(420, 300)
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.05, 0.12, 0.98)
	sb.border_color = Color(0.4, 0.85, 1.0, 0.9)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(16)
	sb.shadow_color = Color(0.2, 0.6, 1.0, 0.3)
	sb.shadow_size = 16
	card.add_theme_stylebox_override("panel", sb)
	add_child(card)
	_text(card, "🏆 WELCOME TO THE LEADERBOARD" if welcome else "✏️ CHANGE YOUR NAME", Vector2(0, 18), 15, Color(1.0, 0.85, 0.3), 2)
	_text(card, "Pick the name other players will see." if welcome else "Pick a new name. Your scores stay.", Vector2(0, 52), 11, Color(0.75, 0.8, 0.95), 1)
	_edit = LineEdit.new()
	_edit.position = Vector2(40, 86)
	_edit.size = Vector2(340, 52)
	_edit.max_length = 16
	_edit.text = Online.player_name()
	_edit.placeholder_text = "Your name"
	_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_edit.select_all_on_focus = true
	_edit.add_theme_font_override("font", UIFont.title(1))
	_edit.add_theme_font_size_override("font_size", 20)
	var eb = StyleBoxFlat.new()
	eb.bg_color = Color(0.08, 0.1, 0.2, 1)
	eb.border_color = Color(0.4, 0.85, 1.0, 0.7)
	eb.set_border_width_all(2)
	eb.set_corner_radius_all(10)
	_edit.add_theme_stylebox_override("normal", eb)
	_edit.add_theme_stylebox_override("focus", eb)
	_edit.text_submitted.connect(func(_t): _on_save())
	card.add_child(_edit)
	_err = _text(card, "3–16 letters or numbers", Vector2(0, 146), 11, Color(0.6, 0.65, 0.85), 1)
	_save = _button(card, "✔ SAVE", Vector2(40, 186), Vector2(340, 46), Color(0.3, 1.0, 0.55), _on_save)
	var keep_text = (Lang.t("KEEP \"%s\"") % Online.player_name()) if welcome else "CANCEL"
	_button(card, keep_text, Vector2(40, 240), Vector2(340, 40), Color(0.6, 0.65, 0.85), func(): _close(false))
	if welcome:
		AnalyticsManager.design_event("Online:NamePrompt")

func _on_save() -> void:
	var n = _edit.text.strip_edges()
	while n.contains("  "):
		n = n.replace("  ", " ")
	if n == Online.player_name():
		_close(false)
		return
	if n.length() < 3 or n.length() > 16:
		_show_err("invalid")
		return
	_save.disabled = true
	_save.text = "⏳ SAVING…"
	Online.rename(n, func(ok: bool, code: String):
		if not is_instance_valid(self):
			return
		_save.disabled = false
		_save.text = "✔ SAVE"
		if ok:
			AnalyticsManager.design_event("Online:Rename:%s" % ("Welcome" if welcome else "Later"))
			_close(true)
		else:
			_show_err(code))

func _show_err(code: String) -> void:
	_err.text = ERRORS.get(code, "Something went wrong. Please try again.")
	_err.add_theme_color_override("font_color", Color(1.0, 0.45, 0.4))

func _close(changed: bool) -> void:
	if _done:
		return
	_done = true
	Online.mark_name_prompted()
	closed.emit(changed)
	queue_free()

func _text(parent: Control, t: String, pos: Vector2, fs: int, col: Color, sp: int) -> Label:
	var l = Label.new()
	l.text = t
	l.position = pos
	l.size = Vector2(420, 24)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", UIFont.title(sp))
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func _button(parent: Control, t: String, pos: Vector2, sz: Vector2, col: Color, cb: Callable) -> Button:
	var b = Button.new()
	b.text = t
	b.position = pos
	b.size = sz
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", UIFont.title(2))
	b.add_theme_font_size_override("font_size", 14)
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(col.r * 0.2, col.g * 0.2, col.b * 0.25, 1)
	sb.border_color = Color(col.r, col.g, col.b, 0.8)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		b.add_theme_stylebox_override(st, sb)
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color"]:
		b.add_theme_color_override(st, col)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b
