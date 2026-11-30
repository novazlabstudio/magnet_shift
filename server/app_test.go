package main

// Testler gerçek bir PostgreSQL ister: TEST_DATABASE_URL (yönetici bağlantısı; testler "ms_test" veritabanını
// her çalıştırmada sıfırdan kurar). Tanımlı değilse veritabanı testleri atlanır.

import (
	"bytes"
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"
)

const testKey = "test-signing-key"

type env struct {
	t   *testing.T
	app *App
	srv *httptest.Server
	adm *httptest.Server
	now time.Time
}

func newEnv(t *testing.T) *env {
	t.Helper()
	admin := os.Getenv("TEST_DATABASE_URL")
	if admin == "" {
		t.Skip("TEST_DATABASE_URL yok")
	}
	ctx := context.Background()
	root, err := pgxpool.New(ctx, admin)
	if err != nil {
		t.Fatal(err)
	}
	root.Exec(ctx, `DROP DATABASE IF EXISTS ms_test WITH (FORCE)`)
	if _, err := root.Exec(ctx, `CREATE DATABASE ms_test`); err != nil {
		t.Fatal(err)
	}
	root.Close()
	u, _ := url.Parse(admin)
	u.Path = "/ms_test"
	db, err := pgxpool.New(ctx, u.String())
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(db.Close)
	if err := migrate(ctx, db); err != nil {
		t.Fatal(err)
	}
	if err := migrate(ctx, db); err != nil { // ikinci kez: hiçbir şey yapmamalı
		t.Fatal(err)
	}
	e := &env{t: t}
	// Pazartesi 2026-11-23 15:00 Türkiye saati
	e.now = time.Date(2026, 11, 23, 15, 0, 0, 0, trLoc)
	e.app = NewApp(Config{SigningKey: testKey}, db)
	e.app.now = func() time.Time { return e.now }
	e.srv = httptest.NewServer(e.app.Routes())
	e.adm = httptest.NewServer(e.app.AdminRoutes())
	t.Cleanup(e.srv.Close)
	t.Cleanup(e.adm.Close)
	return e
}

func sign(b []byte) string {
	m := hmac.New(sha256.New, []byte(testKey))
	m.Write(b)
	return hex.EncodeToString(m.Sum(nil))
}

func (e *env) do(method, path, token string, body any, sig bool) (int, map[string]any) {
	e.t.Helper()
	var raw []byte
	if body != nil {
		raw, _ = json.Marshal(body)
	}
	req, _ := http.NewRequest(method, e.srv.URL+path, bytes.NewReader(raw))
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	if sig && method == http.MethodPost {
		req.Header.Set("X-Sig", sign(raw))
	}
	res, err := http.DefaultClient.Do(req)
	if err != nil {
		e.t.Fatal(err)
	}
	defer res.Body.Close()
	out := map[string]any{}
	json.NewDecoder(res.Body).Decode(&out)
	return res.StatusCode, out
}

func (e *env) post(path, token string, body any) (int, map[string]any) {
	return e.do(http.MethodPost, path, token, body, true)
}

func (e *env) get(path, token string) (int, map[string]any) {
	return e.do(http.MethodGet, path, token, nil, false)
}

func (e *env) adminPost(path string, body any) map[string]any {
	raw, _ := json.Marshal(body)
	res, err := http.Post(e.adm.URL+path, "application/json", bytes.NewReader(raw))
	if err != nil {
		e.t.Fatal(err)
	}
	defer res.Body.Close()
	out := map[string]any{}
	json.NewDecoder(res.Body).Decode(&out)
	return out
}

func (e *env) register() (string, string) {
	e.t.Helper()
	code, out := e.post("/v1/register", "", map[string]any{"lang": "en", "app": "1.3.1"})
	if code != 200 {
		e.t.Fatalf("kayıt: %d %v", code, out)
	}
	return out["token"].(string), out["name"].(string)
}

var seq = 0

// score: sonuç gönderir (played_at = şimdiki an), durumu döner.
func (e *env) score(tok, board string, value int64, dur float64) string {
	e.t.Helper()
	return e.scoreLvl(tok, board, value, dur, 0)
}

func (e *env) scoreLvl(tok, board string, value int64, dur float64, level int) string {
	e.t.Helper()
	seq++
	e.now = e.now.Add(time.Minute)
	code, out := e.post("/v1/scores", tok, map[string]any{
		"sid": fmt.Sprintf("s%d", seq), "board": board, "value": value, "duration": dur,
		"level": level, "hero": 2, "played_at": e.now.Unix(),
	})
	if code != 200 {
		e.t.Fatalf("sonuç: %d %v", code, out)
	}
	return out["status"].(string)
}

func (e *env) board(tok, board, per string) map[string]any {
	e.t.Helper()
	code, out := e.get("/v1/board?board="+board+"&period="+per, tok)
	if code != 200 {
		e.t.Fatalf("sıralama: %d %v", code, out)
	}
	return out
}

func entries(b map[string]any) []map[string]any {
	var out []map[string]any
	for _, x := range b["entries"].([]any) {
		out = append(out, x.(map[string]any))
	}
	return out
}

func num(v any) int64 { return int64(v.(float64)) }

// ---------------- dönemler ----------------

func TestPeriods(t *testing.T) {
	tm := time.Date(2026, 11, 23, 0, 30, 0, 0, trLoc) // Pazartesi, Türkiye 00:30 = UTC önceki gün 21:30
	cases := map[string]string{"day": "2026-11-23", "week": "2026-W48", "month": "2026-11", "quarter": "2026-Q4"}
	for p, want := range cases {
		if got := periodKey(p, tm.UTC()); got != want {
			t.Errorf("%s: %s, beklenen %s", p, got, want)
		}
	}
	if prevKey("day", tm) != "2026-11-22" || prevKey("week", tm) != "2026-W47" || prevKey("quarter", tm) != "2026-Q3" {
		t.Error("önceki dönem yanlış")
	}
	if !boardHas("campaign", "quarter") || !boardHas("dash", "day") || validBoard("daily") || validBoard("endless") {
		t.Error("sıralama dönemleri yanlış")
	}
}

func TestNames(t *testing.T) {
	ok := []string{"Ali", "MagnetKing", "Çılgın Şimşek", "x_Ferro_x", "Player One"}
	for _, n := range ok {
		if c := checkName(n); c != "" {
			t.Errorf("%q reddedildi: %s", n, c)
		}
	}
	bad := map[string]string{"ab": "invalid", "Player-12345": "reserved", "MagnetShift": "reserved", "f.u.c.k": "invalid", "fuckboy": "profane", " Ali": "invalid", "player 2": "reserved"}
	for n, want := range bad {
		if c := checkName(n); c != want {
			t.Errorf("%q: %q, beklenen %q", n, c, want)
		}
	}
}

// ---------------- akış ----------------

func TestRegisterRenameSignature(t *testing.T) {
	e := newEnv(t)
	tok, name := e.register()
	if len(name) != len("Player-12345") {
		t.Fatalf("otomatik ad: %s", name)
	}
	code, out := e.get("/v1/me", tok)
	if code != 200 || out["name"] != name || out["custom"] != false {
		t.Fatalf("me: %d %v", code, out)
	}
	// imzasız istek
	if code, _ := e.do("POST", "/v1/name", tok, map[string]any{"name": "Zed"}, false); code != 401 {
		t.Fatalf("imzasız istek kabul edildi: %d", code)
	}
	if code, out := e.post("/v1/name", tok, map[string]any{"name": "Zeynep"}); code != 200 || out["name"] != "Zeynep" {
		t.Fatalf("ad: %d %v", code, out)
	}
	// bekleme süresi; büyük/küçük harf düzeltmesi serbest
	if code, out := e.post("/v1/name", tok, map[string]any{"name": "Mert"}); code != 429 {
		t.Fatalf("bekleme yok: %d %v", code, out)
	}
	if code, _ := e.post("/v1/name", tok, map[string]any{"name": "ZEYNEP"}); code != 200 {
		t.Fatal("harf düzeltmesi reddedildi")
	}
	tok2, _ := e.register()
	if code, out := e.post("/v1/name", tok2, map[string]any{"name": "zeynep"}); code != 409 {
		t.Fatalf("aynı ad alındı: %d %v", code, out)
	}
	if code, _ := e.get("/v1/me", "x"+tok[1:]); code != 401 {
		t.Fatal("bilinmeyen kimlik kabul edildi")
	}
}

func TestScoresAndRanking(t *testing.T) {
	e := newEnv(t)
	a, _ := e.register()
	b, _ := e.register()
	c, _ := e.register()
	e.post("/v1/name", a, map[string]any{"name": "Alpha"})
	e.post("/v1/name", b, map[string]any{"name": "Bravo"})

	// Campaign: dönemde level başına en iyi puanların TOPLAMI
	if st := e.scoreLvl(a, "campaign", 230, 40, 1); st != "counted" {
		t.Fatal(st)
	}
	e.scoreLvl(a, "campaign", 200, 40, 1) // daha kötü: toplam değişmez
	e.scoreLvl(a, "campaign", 150, 40, 2) // 230 + 150 = 380
	e.scoreLvl(b, "campaign", 300, 40, 1)
	e.scoreLvl(c, "campaign", 390, 40, 5)
	e.scoreLvl(a, "campaign", 250, 40, 1) // level 1 iyileşti: +20 → 400
	bd := e.board(a, "campaign", "week")
	en := entries(bd)
	if len(en) != 3 || en[0]["name"] != "Alpha" || num(en[0]["value"]) != 400 || num(en[1]["value"]) != 390 || en[2]["name"] != "Bravo" {
		t.Fatalf("campaign sıralama: %v", en)
	}
	if me := bd["me"].(map[string]any); num(me["rank"]) != 1 || num(me["value"]) != 400 {
		t.Fatalf("benim sıram: %v", me)
	}
	if bd["asc"] != false || num(bd["total"]) != 3 {
		t.Fatalf("meta: %v", bd)
	}
	// Dash: büyük olan iyi; daha kötü sonuç rekoru düşürmez
	e.score(b, "dash", 500, 60)
	e.score(b, "dash", 300, 60)
	if en := entries(e.board(a, "dash", "day")); num(en[0]["value"]) != 500 {
		t.Fatalf("dash: %v", en)
	}
	// Kaldırılan sıralamalar
	if code, _ := e.get("/v1/board?board=endless&period=day", a); code != 400 {
		t.Fatal("endless sıralaması kapalı olmalı")
	}

	// Sınırlar
	checks := []struct {
		board string
		v     int64
		dur   float64
		want  string
	}{
		{"dash", 501, 99999, "rejected:values"},
		{"dash", 2000, 60, "rejected:cap"},
		{"dash", 900, 60, "counted"},
		{"vortex", 3000, 10, "rejected:cap"},
		{"vortex", 25000, 60, "counted"}, // şüpheli: sayılır, yönetici listesine düşer
		{"vortex", 1800, 62, "counted"},
	}
	for _, ch := range checks {
		if s := e.score(c, ch.board, ch.v, ch.dur); s != ch.want {
			t.Errorf("%s %d/%v: %s, beklenen %s", ch.board, ch.v, ch.dur, s, ch.want)
		}
	}
	for _, ch := range []struct {
		v     int64
		dur   float64
		level int
		want  string
	}{{200, 30, 0, "rejected:level"}, {200, 30, 51, "rejected:level"}, {900, 30, 3, "rejected:cap"}, {50, 30, 3, "rejected:cap"}, {200, 1, 3, "rejected:fast"}} {
		if s := e.scoreLvl(c, "campaign", ch.v, ch.dur, ch.level); s != ch.want {
			t.Errorf("campaign %d/%v/L%d: %s, beklenen %s", ch.v, ch.dur, ch.level, s, ch.want)
		}
	}
	res, err := http.Get(e.adm.URL + "/admin/suspicious")
	if err != nil {
		t.Fatal(err)
	}
	var sus []map[string]any
	json.NewDecoder(res.Body).Decode(&sus)
	res.Body.Close()
	if len(sus) == 0 || sus[0]["status"] == "" {
		t.Fatalf("şüpheli listesi boş: %v", sus)
	}
	// Tekrar gönderim çift sayılmaz
	body := map[string]any{"sid": "dup", "board": "dash", "value": 100, "duration": 30, "played_at": e.now.Unix()}
	e.post("/v1/scores", a, body)
	if _, out := e.post("/v1/scores", a, body); out["status"] != "duplicate" {
		t.Fatalf("tekrar: %v", out)
	}
	// Eski/gelecek zamanlı sonuç
	if _, out := e.post("/v1/scores", a, map[string]any{"sid": "old", "board": "dash", "value": 100, "duration": 30,
		"played_at": e.now.Add(-50 * time.Hour).Unix()}); out["status"] != "rejected:old" {
		t.Fatalf("eski: %v", out)
	}
	if code, _ := e.post("/v1/scores", a, map[string]any{"sid": "x", "board": "pvp", "value": 1, "played_at": e.now.Unix()}); code != 400 {
		t.Fatal("bilinmeyen sıralama kabul edildi")
	}
}

func TestBanRemovesEntries(t *testing.T) {
	e := newEnv(t)
	a, _ := e.register()
	e.post("/v1/name", a, map[string]any{"name": "Cheater"})
	e.score(a, "dash", 500, 60)
	out := e.adminPost("/admin/ban", map[string]any{"name": "cheater"})
	if num(out["removed_entries"]) != 4 {
		t.Fatalf("yasak: %v", out)
	}
	if s := e.score(a, "dash", 500, 60); s != "banned" {
		t.Fatalf("yasaklı sonuç: %s", s)
	}
	b, _ := e.register()
	if len(entries(e.board(b, "dash", "day"))) != 0 {
		t.Fatal("yasaklı oyuncu sıralamada")
	}
}

func TestFinalizeRewards(t *testing.T) {
	e := newEnv(t)
	ctx := context.Background()
	toks := []string{}
	for i := 0; i < 4; i++ {
		tk, _ := e.register()
		toks = append(toks, tk)
		e.score(tk, "dash", int64(100*(i+1)), 60) // 4. oyuncu en iyi
	}
	solo, _ := e.register()
	e.score(solo, "vortex", 900, 60) // vortex'te tek kişi: ödül yok (en az 3 oyuncu)

	// Ertesi güne geç: günlük dönem kapanır
	e.now = time.Date(2026, 11, 24, 0, 5, 0, 0, trLoc)
	n, err := e.app.finalizeDue(ctx)
	if err != nil || n != 1 {
		t.Fatalf("kapanış: %d %v", n, err)
	}
	if n, _ := e.app.finalizeDue(ctx); n != 0 {
		t.Fatal("aynı dönem iki kez kapandı")
	}
	_, out := e.get("/v1/rewards", toks[3])
	rw := out["rewards"].([]any)
	if len(rw) != 1 {
		t.Fatalf("ödül: %v", out)
	}
	r0 := rw[0].(map[string]any)
	if r0["board"] != "dash" || num(r0["rank"]) != 1 || num(r0["coins"]) != int64(RewardCoins["day"][0]) {
		t.Fatalf("ödül içeriği: %v", r0)
	}
	if out["badges"].(map[string]any)["g"].(float64) != 1 {
		t.Fatalf("rozet: %v", out["badges"])
	}
	if _, out := e.get("/v1/rewards", toks[0]); len(out["rewards"].([]any)) != 0 {
		t.Fatal("4. sıradakine ödül verildi")
	}
	if _, out := e.get("/v1/rewards", solo); len(out["rewards"].([]any)) != 0 {
		t.Fatal("tek kişilik sıralamaya ödül verildi")
	}
	// onay
	e.post("/v1/rewards/ack", toks[3], map[string]any{"ids": []int64{num(r0["id"])}})
	if _, out := e.get("/v1/rewards", toks[3]); len(out["rewards"].([]any)) != 0 {
		t.Fatal("onaylanan ödül tekrar geldi")
	}
	// Dünün şampiyonları yeni günün sıralamasında
	bd := e.board(toks[0], "dash", "day")
	if prev := bd["prev"].([]any); len(prev) != 3 || num(prev[0].(map[string]any)["value"]) != 400 {
		t.Fatalf("önceki dönem: %v", bd["prev"])
	}
	if len(entries(bd)) != 0 {
		t.Fatal("yeni gün boş olmalı")
	}
	// Haftalık hâlâ açık
	if len(entries(e.board(toks[0], "dash", "week"))) != 4 {
		t.Fatal("haftalık sıralama kayboldu")
	}
}

func TestPeriodResults(t *testing.T) {
	e := newEnv(t)
	toks := []string{}
	for i := 0; i < 4; i++ {
		tk, _ := e.register()
		toks = append(toks, tk)
		e.score(tk, "dash", int64(100*(i+1)), 60) // 4. oyuncu (toks[3]) en iyi
	}
	e.scoreLvl(toks[0], "campaign", 200, 30, 1) // tek kişilik: sıralama var, ödül yok
	if _, out := e.get("/v1/results", toks[3]); len(out["results"].([]any)) != 0 {
		t.Fatal("dönem bitmeden sonuç geldi")
	}
	e.now = time.Date(2026, 11, 24, 0, 5, 0, 0, trLoc)
	if _, err := e.app.finalizeDue(context.Background()); err != nil {
		t.Fatal(err)
	}
	late, _ := e.register() // kapanıştan sonra gelen oyuncu eski dönemi görmez
	if _, out := e.get("/v1/results", late); len(out["results"].([]any)) != 0 {
		t.Fatal("yeni oyuncuya eski sonuç geldi")
	}
	_, out := e.get("/v1/results", toks[3])
	rs := out["results"].([]any)
	if len(rs) != 1 {
		t.Fatalf("sonuçlar: %v", out)
	}
	r := rs[0].(map[string]any)
	if r["board"] != "dash" || r["period"] != "day" || num(r["rank"]) != 1 || num(r["total"]) != 4 || num(r["coins"]) != 40 || r["medal"] != "gold" || num(r["value"]) != 400 {
		t.Fatalf("kazanan sonucu: %v", r)
	}
	_, out0 := e.get("/v1/results", toks[0])
	got := map[string]map[string]any{}
	for _, x := range out0["results"].([]any) {
		m := x.(map[string]any)
		got[m["board"].(string)] = m
	}
	if num(got["dash"]["rank"]) != 4 || num(got["dash"]["coins"]) != 0 || got["dash"]["medal"] != nil {
		t.Fatalf("4. sıra: %v", got["dash"])
	}
	if num(got["campaign"]["rank"]) != 1 || num(got["campaign"]["total"]) != 1 || num(got["campaign"]["coins"]) != 0 {
		t.Fatalf("campaign (az oyuncu, ödülsüz): %v", got["campaign"])
	}
	// onay: bir daha gelmez
	if code, _ := e.post("/v1/results/ack", toks[3], map[string]any{"upto": out["upto"]}); code != 200 {
		t.Fatal("onay başarısız")
	}
	if _, out := e.get("/v1/results", toks[3]); len(out["results"].([]any)) != 0 {
		t.Fatal("onaylanan sonuç tekrar geldi")
	}
	// haftalık kapanınca yeniden gelir
	e.now = time.Date(2026, 11, 30, 0, 5, 0, 0, trLoc)
	e.app.finalizeDue(context.Background())
	_, out = e.get("/v1/results", toks[3])
	periods := map[string]bool{}
	for _, x := range out["results"].([]any) {
		periods[x.(map[string]any)["period"].(string)] = true
	}
	if !periods["week"] || periods["day"] {
		t.Fatalf("haftalık sonuç: %v", out)
	}
}
