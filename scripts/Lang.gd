extends Node

# Dil (autoload "Lang", listenin EN BAŞINDA): İngilizce (kaynak dil) + Türkçe.
# - Kaynak metinler İngilizce yazılır; Türkçesi scripts/lang_tr.gd sözlüğündedir (anahtar = İngilizce metin).
# - Label/Button'a düz yazılan metinler Godot'nun otomatik çevirisiyle çevrilir.
#   %d/%s içeren, birleştirilen ya da draw_string ile çizilen metinler kodda Lang.t("...") ile çevrilir.
# - Seçim Progress.data["lang"]: ilk kurulumda telefonun dili (tr → Türkçe, diğerleri İngilizce);
#   1.4.1'den önce yüklemiş oyuncular İngilizce devam eder. Ayarlar'dan değiştirilir.
# - Oyuncu adları gibi kullanıcı metinleri çevrilmesin: o etiketlerde auto_translate_mode = DISABLED.

const SUPPORTED := ["en", "tr"]
const NAMES := {"en": "ENGLISH", "tr": "TÜRKÇE"}

var code: String = "en"

func _ready() -> void:
	var t := Translation.new()
	t.locale = "tr"
	var dict: Dictionary = load("res://scripts/lang_tr.gd").STRINGS
	for k in dict:
		t.add_message(k, dict[k])
	TranslationServer.add_translation(t)
	set_language("en")

func set_language(c: String) -> void:
	code = c if c in SUPPORTED else "en"
	TranslationServer.set_locale(code)

# İlk kurulumda telefonun diline göre
static func detect() -> String:
	return "tr" if OS.get_locale_language() == "tr" else "en"

func t(s: String) -> String:
	return String(TranslationServer.translate(s))

# İngilizce çoğul eki (Türkçede yok): plural(n, "S") → n != 1 ise "S"
func plural(n: int, suffix: String = "s") -> String:
	return "" if code == "tr" or n == 1 else suffix

func is_tr() -> bool:
	return code == "tr"
