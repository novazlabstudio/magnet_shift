extends Node

# Çevrimiçi sıralama istemcisi (autoload "Online"). Sunucu: server/ (api.novazlabstudio.com/magnetshift).
# - İlk açılışta sunucudan oyuncu kimliği (token) ve otomatik ad (Player-12345) alınır; Progress kaydında saklanır.
# - Sonuçlar (normal oyunda level puanı, Dash mesafesi, Vortex puanı) kuyruğa yazılır ve sırayla gönderilir;
#   internet yoksa bekler, sonra gönderilir.
# - Dönem ödülleri: önce coin verilir ve kaydedilir, sonra sunucuya onay gönderilir. Verilen ödül kimlikleri
#   saklandığı için onay ulaşmasa bile aynı ödül iki kez verilmez.
# - Oyun sırasında ağ kullanılmaz: istekler sonuç ekranında, menüde ve sıralama ekranında yapılır.
# Anahtarlar: OnlineKeys.gd (git'e girmez; ./server/deploy/deploy.sh keys yazar). Dosya yoksa hiçbir şey yapılmaz.

signal profile_changed
signal rewards_granted(rewards: Array)

const KEYS_PATH := "res://scripts/OnlineKeys.gd"
const QUEUE_MAX := 60
const GRANTED_KEEP := 200
const RETRY_SEC := 45.0
const TIMEOUT_SEC := 12.0

const BOARDS := ["campaign", "dash", "vortex"]

var active := false
var api_base := ""
var _sign_key := ""
# Testler gerçek ağ yerine bunu kullanır: func(method: String, path: String, body: String) -> Dictionary
# Dönüş: {"code": int (0 = bağlantı yok), "data": Dictionary}
var transport: Callable = Callable()

var _busy := false
var _retry_t := 0.0
var _reward_check_pending := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Başsız çalışmalar (otomatik testler) gerçek sunucuya asla bağlanmaz (sahte oyuncu oluşmasın).
	if DisplayServer.get_name() == "headless":
		return
	active = _load_keys()
	if active:
		_kick.call_deferred()

func _load_keys() -> bool:
	if not ResourceLoader.exists(KEYS_PATH):
		return false
	var s = load(KEYS_PATH)
	if s == null:
		return false
	var c: Dictionary = s.get_script_constant_map()
	api_base = str(c.get("API_BASE", "")).trim_suffix("/")
	_sign_key = str(c.get("SIGNING_KEY", ""))
	return api_base.begins_with("https://") and _sign_key.length() >= 16

# Testler / ekran görüntüsü düzeneği için: gerçek anahtar dosyası olmadan etkinleştirir.
func configure_for_test(base: String, key: String, fake: Callable) -> void:
	api_base = base
	_sign_key = key
	transport = fake
	active = true
	_busy = false
	_retry_t = 0.0

# ── Kayıtlı durum (Progress.data["online"]) ─────────────────────────────────
static func default_state() -> Dictionary:
	# name_prompted: ad penceresi gösterildi mi; rename_credit: izlenmiş reklamla kazanılmış ad değiştirme hakkı
	return {"token": "", "name": "", "custom": false, "badges": {"g": 0, "s": 0, "b": 0}, "queue": [], "granted": [],
		"name_prompted": false, "rename_credit": 0, "seq": 0}

func state() -> Dictionary:
	var s = Progress.data.get("online")
	if typeof(s) != TYPE_DICTIONARY:
		s = {}
		Progress.data["online"] = s
	var d := default_state()
	for k in d:
		if not s.has(k) or typeof(s[k]) != typeof(d[k]):
			s[k] = d[k]
	# JSON'dan sayılar ondalıklı okunur; ödül kimlikleri tam sayıya çevrilir (has() karşılaştırması için).
	var g: Array = s["granted"]
	for i in g.size():
		if typeof(g[i]) == TYPE_FLOAT:
			g[i] = int(g[i])
	return s

func registered() -> bool:
	return str(state()["token"]) != ""

func player_name() -> String:
	return str(state()["name"])

func badges() -> Dictionary:
	return state()["badges"]

# Sıralama ilk açıldığında ad sorulsun mu (kayıt olmuş, ad henüz hiç sorulmamış)
func needs_name_prompt() -> bool:
	var s := state()
	return active and registered() and not bool(s["name_prompted"]) and not bool(s["custom"])

func mark_name_prompted() -> void:
	state()["name_prompted"] = true
	Progress._save()

# Sonradan ad değiştirmek reklam ister (ilk penceredeki değişiklik ücretsizdir).
func rename_needs_ad() -> bool:
	var s := state()
	return bool(s["name_prompted"]) and int(s["rename_credit"]) <= 0

func grant_rename_credit() -> void:
	state()["rename_credit"] = 1
	Progress._save()

# ── Genel kullanım ──────────────────────────────────────────────────────────

# Sonuç gönderir. board: campaign | dash | vortex; duration: oynanış süresi (sn); level: campaign için level no
func submit(board: String, value: int, duration: float, level: int = 0) -> void:
	if not active or value <= 0 or not board in BOARDS:
		return
	var s := state()
	s["seq"] = int(s["seq"]) + 1
	var q: Array = s["queue"]
	q.append({
		"sid": "%d-%d-%d" % [int(Time.get_unix_time_from_system()), int(s["seq"]), randi() % 100000],
		"board": board, "value": value, "duration": snappedf(duration, 0.1), "level": level,
		"hero": HeroManager.get_hero(), "played_at": int(Time.get_unix_time_from_system()),
	})
	while q.size() > QUEUE_MAX:
		q.pop_front()
	Progress._save()
	_kick()

# Ana menü açılınca: bekleyen ödüller sorulur (kuyruk boşaldıktan sonra).
func check_rewards() -> void:
	if not active:
		return
	_reward_check_pending = true
	_kick()

# Sıralama ister. done(ok: bool, data: Dictionary)
func fetch_board(board: String, period: String, done: Callable) -> void:
	if not active:
		done.call(false, {"error": "offline"})
		return
	if not registered():
		_kick()
		done.call(false, {"error": "not_registered"})
		return
	_request("GET", "/v1/board?board=%s&period=%s" % [board, period], {}, func(code: int, data: Dictionary):
		if code == 200:
			var me = data.get("me")
			if typeof(me) == TYPE_DICTIONARY and typeof(me.get("badges")) == TYPE_DICTIONARY:
				state()["badges"] = _clean_badges(me["badges"])
		elif code == 401:
			_forget_token()
		done.call(code == 200, data))

# Dönem sonu sonuçları (son görülenden sonra kapanan dönemlerde oyuncunun sırası/ödülü).
# done(results: Array, upto: String). Gösterildikten sonra ack_results(upto) çağrılır: bir daha gelmez.
func fetch_results(done: Callable) -> void:
	if not active or not registered():
		done.call([], "")
		return
	_request("GET", "/v1/results", {}, func(code: int, data: Dictionary):
		var list: Array = []
		if code == 200:
			for r in data.get("results", []):
				if typeof(r) == TYPE_DICTIONARY:
					list.append(r)
		done.call(list, str(data.get("upto", ""))))

func ack_results(upto: String) -> void:
	if not active or not registered() or upto == "":
		return
	_request("POST", "/v1/results/ack", {"upto": upto}, func(_c: int, _d: Dictionary): pass)

# Ad değiştirir. done(ok: bool, error_code: String)
func rename(new_name: String, done: Callable) -> void:
	if not active or not registered():
		done.call(false, "offline")
		return
	_request("POST", "/v1/name", {"name": new_name}, func(code: int, data: Dictionary):
		if code == 200:
			var s := state()
			s["name"] = str(data.get("name", new_name))
			s["custom"] = true
			s["name_prompted"] = true
			s["rename_credit"] = 0
			Progress._save()
			profile_changed.emit()
			done.call(true, "")
		else:
			done.call(false, str(data.get("error", "offline" if code == 0 else "server"))))

# ── İç işleyiş ──────────────────────────────────────────────────────────────

func _process(delta: float) -> void:
	if not active or _busy:
		return
	if _retry_t > 0.0:
		_retry_t -= delta
		if _retry_t <= 0.0:
			_kick()

# Sıradaki işi başlatır: kayıt → kuyruk → ödül kontrolü.
func _kick() -> void:
	if not active or _busy or _retry_t > 0.0:
		return
	if not registered():
		_register()
		return
	var q: Array = state()["queue"]
	if not q.is_empty():
		_send(q[0])
		return
	if _reward_check_pending:
		_reward_check_pending = false
		_check_rewards_now()

func _forget_token() -> void:
	# Sunucu bu oyuncuyu tanımıyor (ör. veritabanı sıfırlandı): yeniden kayıt olunur, kuyruk korunur.
	state()["token"] = ""
	Progress._save()

func _register() -> void:
	_busy = true
	var body := {"lang": OS.get_locale_language(), "app": str(ProjectSettings.get_setting("application/config/version", ""))}
	_request("POST", "/v1/register", body, func(code: int, data: Dictionary):
		_busy = false
		if code == 200 and str(data.get("token", "")) != "":
			var s := state()
			s["token"] = str(data["token"])
			s["name"] = str(data.get("name", ""))
			s["custom"] = false
			s["name_prompted"] = false   # yeni kimlik: ad yeniden ücretsiz sorulur
			Progress._save()
			profile_changed.emit()
			_kick()
		else:
			_retry_t = RETRY_SEC)

func _send(item: Dictionary) -> void:
	_busy = true
	_request("POST", "/v1/scores", item, func(code: int, data: Dictionary):
		_busy = false
		var q: Array = state()["queue"]
		if code == 0 or code >= 500 or code == 429:
			_retry_t = RETRY_SEC   # bağlantı/sunucu sorunu: sonuç kuyrukta kalır
			return
		if code == 401:
			_forget_token()
			_kick()
			return
		# 200 (sayıldı / reddedildi / zaten vardı) veya 400: tekrar göndermenin anlamı yok
		if not q.is_empty() and str(q[0].get("sid", "")) == str(item.get("sid", "")):
			q.pop_front()
			Progress._save()
		if code == 200 and str(data.get("status", "")) != "counted":
			print("[Online] sonuç sayılmadı: %s" % data.get("status", ""))
		_kick())

func _check_rewards_now() -> void:
	_busy = true
	_request("GET", "/v1/rewards", {}, func(code: int, data: Dictionary):
		_busy = false
		if code != 200:
			return
		if typeof(data.get("badges")) == TYPE_DICTIONARY:
			state()["badges"] = _clean_badges(data["badges"])
		var granted: Array = state()["granted"]
		var fresh: Array = []
		var ids: Array = []
		var total := 0
		for r in data.get("rewards", []):
			if typeof(r) != TYPE_DICTIONARY:
				continue
			var id := int(r.get("id", 0))
			if id <= 0:
				continue
			ids.append(id)
			if granted.has(id):
				continue
			total += clampi(int(r.get("coins", 0)), 0, 5000)
			granted.append(id)
			fresh.append(r)
		while granted.size() > GRANTED_KEEP:
			granted.pop_front()
		Progress._save()   # verilen ödül kimlikleri onaydan ÖNCE kaydedilir
		if total > 0:
			Progress.add_coins(total, "Leaderboard")   # add_coins kendisi kaydeder
		if not fresh.is_empty():
			AnalyticsManager.design_event("Online:Reward", float(total))
			rewards_granted.emit(fresh)
			profile_changed.emit()
		if not ids.is_empty():
			_request("POST", "/v1/rewards/ack", {"ids": ids}, func(_c: int, _d: Dictionary): pass))

static func _clean_badges(b: Dictionary) -> Dictionary:
	return {"g": maxi(0, int(b.get("g", 0))), "s": maxi(0, int(b.get("s", 0))), "b": maxi(0, int(b.get("b", 0)))}

func sign_body(body: String) -> String:
	return Crypto.new().hmac_digest(HashingContext.HASH_SHA256, _sign_key.to_utf8_buffer(), body.to_utf8_buffer()).hex_encode()

# done(code: int, data: Dictionary). code 0 = bağlantı yok / zaman aşımı.
func _request(method: String, path: String, body: Dictionary, done: Callable) -> void:
	var text := "" if method == "GET" else JSON.stringify(body)
	if transport.is_valid():
		var res: Dictionary = transport.call(method, path, text)
		done.call(int(res.get("code", 0)), res.get("data", {}))
		return
	var http := HTTPRequest.new()
	http.timeout = TIMEOUT_SEC
	add_child(http)
	var headers := PackedStringArray(["Content-Type: application/json"])
	var tok := str(state()["token"])
	if tok != "":
		headers.append("Authorization: Bearer " + tok)
	if method == "POST":
		headers.append("X-Sig: " + sign_body(text))
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, raw: PackedByteArray):
		http.queue_free()
		var data = {}
		if result == HTTPRequest.RESULT_SUCCESS:
			var parsed = JSON.parse_string(raw.get_string_from_utf8())
			if typeof(parsed) == TYPE_DICTIONARY:
				data = parsed
		else:
			code = 0
		done.call(code, data))
	var err := http.request(api_base + path, headers, HTTPClient.METHOD_POST if method == "POST" else HTTPClient.METHOD_GET, text)
	if err != OK:
		http.queue_free()
		done.call(0, {})
