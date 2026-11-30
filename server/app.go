package main

import (
	"context"
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log"
	"math/big"
	"net"
	"net/http"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgxpool"
)

type App struct {
	cfg Config
	db  *pgxpool.Pool
	now func() time.Time // testlerde zaman ileri alınabilsin

	regMu  sync.Mutex
	regIPs map[string][]time.Time
}

func NewApp(cfg Config, db *pgxpool.Pool) *App {
	return &App{cfg: cfg, db: db, now: time.Now, regIPs: map[string][]time.Time{}}
}

// ---------- yardımcılar ----------

type apiError struct {
	status int
	code   string
}

func (e apiError) Error() string { return e.code }

func errf(status int, code string) error { return apiError{status, code} }

func writeJSON(w http.ResponseWriter, status int, v any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.Header().Set("Cache-Control", "no-store")
	w.WriteHeader(status)
	json.NewEncoder(w).Encode(v)
}

func (a *App) handle(fn func(r *http.Request, body []byte) (any, error)) http.HandlerFunc {
	return a.handleSig(fn, true)
}

func (a *App) handleSig(fn func(r *http.Request, body []byte) (any, error), checkSig bool) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var body []byte
		if r.Method == http.MethodPost {
			b, err := io.ReadAll(io.LimitReader(r.Body, 8<<10))
			if err != nil {
				writeJSON(w, 400, map[string]string{"error": "bad_body"})
				return
			}
			body = b
			if checkSig && !a.signatureOK(r, body) {
				writeJSON(w, 401, map[string]string{"error": "bad_signature"})
				return
			}
		}
		out, err := fn(r, body)
		if err != nil {
			var ae apiError
			if errors.As(err, &ae) {
				writeJSON(w, ae.status, map[string]string{"error": ae.code})
				return
			}
			log.Printf("HATA %s %s: %v", r.Method, r.URL.Path, err)
			writeJSON(w, 500, map[string]string{"error": "server"})
			return
		}
		writeJSON(w, 200, out)
	}
}

// İmza: X-Sig = hex(HMAC-SHA256(anahtar, gövde)). Oyunun içindeki anahtar gerçek bir sır değildir;
// sıradan kurcalamayı (elle istek atmayı) zorlaştırır. Asıl koruma sunucudaki değer/süre sınırlarıdır.
func (a *App) signatureOK(r *http.Request, body []byte) bool {
	if a.cfg.SigningKey == "" {
		return true
	}
	got, err := hex.DecodeString(r.Header.Get("X-Sig"))
	if err != nil {
		return false
	}
	m := hmac.New(sha256.New, []byte(a.cfg.SigningKey))
	m.Write(body)
	return hmac.Equal(got, m.Sum(nil))
}

func (a *App) clientIP(r *http.Request) string {
	// Caddy istemcinin gönderdiği X-Forwarded-For başlığını gerçek adresle değiştirir;
	// bu yüzden yalnızca Caddy arkasında (TRUST_PROXY=1) okunur.
	if a.cfg.TrustProxy {
		if xf := r.Header.Get("X-Forwarded-For"); xf != "" {
			return strings.TrimSpace(strings.Split(xf, ",")[0])
		}
	}
	host, _, err := net.SplitHostPort(r.RemoteAddr)
	if err != nil {
		return r.RemoteAddr
	}
	return host
}

func hashToken(tok string) []byte {
	h := sha256.Sum256([]byte(tok))
	return h[:]
}

type player struct {
	ID        int64
	Name      string
	Custom    bool
	ChangedAt *time.Time
	Banned    bool
	Gold      int
	Silver    int
	Bronze    int
	Hero      int
}

const playerCols = `id, name, custom_name, name_changed_at, banned, gold, silver, bronze, hero`

func scanPlayer(row pgx.Row) (*player, error) {
	p := &player{}
	err := row.Scan(&p.ID, &p.Name, &p.Custom, &p.ChangedAt, &p.Banned, &p.Gold, &p.Silver, &p.Bronze, &p.Hero)
	return p, err
}

func (a *App) auth(ctx context.Context, r *http.Request) (*player, error) {
	tok := strings.TrimPrefix(r.Header.Get("Authorization"), "Bearer ")
	if len(tok) < 32 {
		return nil, errf(401, "no_token")
	}
	p, err := scanPlayer(a.db.QueryRow(ctx,
		`UPDATE players SET last_seen = now() WHERE token_hash = $1 RETURNING `+playerCols, hashToken(tok)))
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, errf(401, "unknown_token")
	}
	return p, err
}

func randInt(n int64) int64 {
	v, err := rand.Int(rand.Reader, big.NewInt(n))
	if err != nil {
		panic(err)
	}
	return v.Int64()
}

func isUnique(err error) bool {
	var pe *pgconn.PgError
	return errors.As(err, &pe) && pe.Code == "23505"
}

func badges(p *player) map[string]int {
	return map[string]int{"g": p.Gold, "s": p.Silver, "b": p.Bronze}
}

func clip(s string, n int) string {
	if len(s) > n {
		return s[:n]
	}
	return s
}

func autoName() string { return fmt.Sprintf("Player-%05d", 10000+randInt(90000)) }

// ---------- kayıt ve ad ----------

func (a *App) registerAllowed(ip string) bool {
	a.regMu.Lock()
	defer a.regMu.Unlock()
	now := a.now()
	keep := a.regIPs[ip][:0]
	for _, t := range a.regIPs[ip] {
		if now.Sub(t) < time.Hour {
			keep = append(keep, t)
		}
	}
	if len(keep) >= MaxRegistersPerIPHour {
		a.regIPs[ip] = keep
		return false
	}
	a.regIPs[ip] = append(keep, now)
	return true
}

func (a *App) register(r *http.Request, body []byte) (any, error) {
	var req struct {
		Lang string `json:"lang"`
		App  string `json:"app"`
	}
	json.Unmarshal(body, &req)
	if !a.registerAllowed(a.clientIP(r)) {
		return nil, errf(429, "too_many")
	}
	tb := make([]byte, 32)
	rand.Read(tb)
	tok := hex.EncodeToString(tb)
	for try := 0; try < 20; try++ {
		name := autoName()
		_, err := a.db.Exec(r.Context(),
			`INSERT INTO players (token_hash, name, name_key, lang, app_version, results_seen_at) VALUES ($1, $2, $3, $4, $5, $6)`,
			hashToken(tok), name, nameKey(name), clip(req.Lang, 8), clip(req.App, 32), a.now())
		if isUnique(err) {
			continue
		}
		if err != nil {
			return nil, err
		}
		return map[string]any{"token": tok, "name": name, "custom": false}, nil
	}
	return nil, errors.New("otomatik ad üretilemedi")
}

func (a *App) me(r *http.Request, _ []byte) (any, error) {
	p, err := a.auth(r.Context(), r)
	if err != nil {
		return nil, err
	}
	return map[string]any{"name": p.Name, "custom": p.Custom, "badges": badges(p), "rename_in": a.renameIn(p)}, nil
}

func (a *App) renameIn(p *player) int {
	if !p.Custom || p.ChangedAt == nil {
		return 0
	}
	left := time.Duration(RenameCooldownSec)*time.Second - a.now().Sub(*p.ChangedAt)
	if left <= 0 {
		return 0
	}
	return int(left.Seconds()) + 1
}

func (a *App) rename(r *http.Request, body []byte) (any, error) {
	p, err := a.auth(r.Context(), r)
	if err != nil {
		return nil, err
	}
	var req struct {
		Name string `json:"name"`
	}
	if json.Unmarshal(body, &req) != nil {
		return nil, errf(400, "bad_body")
	}
	if req.Name == p.Name {
		return map[string]any{"name": p.Name, "custom": p.Custom, "rename_in": a.renameIn(p)}, nil
	}
	if code := checkName(req.Name); code != "" {
		return nil, errf(400, code)
	}
	// Yalnızca büyük/küçük harf düzeltmesi bekleme süresine takılmaz.
	sameKey := nameKey(req.Name) == nameKey(p.Name)
	if !sameKey && a.renameIn(p) > 0 {
		return nil, errf(429, "too_soon")
	}
	_, err = a.db.Exec(r.Context(),
		`UPDATE players SET name = $2, name_key = $3, custom_name = true, name_changed_at = CASE WHEN $4 THEN name_changed_at ELSE $5 END WHERE id = $1`,
		p.ID, req.Name, nameKey(req.Name), sameKey, a.now())
	if isUnique(err) {
		return nil, errf(409, "taken")
	}
	if err != nil {
		return nil, err
	}
	p.Name, p.Custom = req.Name, true
	if !sameKey {
		t := a.now()
		p.ChangedAt = &t
	}
	return map[string]any{"name": p.Name, "custom": true, "rename_in": a.renameIn(p)}, nil
}

// ---------- sonuç gönderme ----------

type scoreReq struct {
	SID      string  `json:"sid"`   // oyunun ürettiği benzersiz sonuç kimliği (tekrar gönderimde çift sayılmaz)
	Board    string  `json:"board"` // campaign | dash | vortex
	Level    int     `json:"level"` // campaign: level numarası (1..50)
	Value    int64   `json:"value"`
	Duration float64 `json:"duration"` // oynanış süresi (saniye)
	Day      string  `json:"day"`      // daily: oyunun Daily Challenge günü (YYYY-MM-DD)
	Hero     int     `json:"hero"`
	PlayedAt int64   `json:"played_at"` // sonucun alındığı an (unix saniye, telefon saati)
}

// validateScore: "ok" | "suspicious" (sayılır, yönetici listesinde görünür) | "rejected:<neden>"
func (a *App) validateScore(q *scoreReq, played, now time.Time) string {
	if q.Value <= 0 || q.Duration < 0 || q.Duration > 6*3600 {
		return "rejected:values"
	}
	if played.After(now.Add(10 * time.Minute)) {
		return "rejected:future"
	}
	if played.Before(now.Add(-MaxScoreAgeHours * time.Hour)) {
		return "rejected:old"
	}
	switch q.Board {
	case "campaign":
		if q.Level < 1 || q.Level > CampaignMaxLevel {
			return "rejected:level"
		}
		if q.Value < 100 || q.Value > CampaignMaxLevelScore {
			return "rejected:cap"
		}
		if q.Duration < CampaignMinSec {
			return "rejected:fast"
		}
	case "dash":
		if float64(q.Value) > q.Duration*DashMaxMetersPerSec+30 {
			return "rejected:cap"
		}
	case "vortex":
		if q.Value > VortexMaxScore || q.Duration > VortexMaxDuration || q.Duration < 20 {
			return "rejected:cap"
		}
		if q.Value > VortexSuspicious {
			return "suspicious"
		}
	default:
		return "rejected:board"
	}
	return "ok"
}

// Yanıt durumları: counted (sayıldı), duplicate (zaten gelmişti), rejected:<neden>, banned.
// Reddedilen sonuçlar da 200 döner: oyun kuyruğundan siler ve tekrar göndermez.
func (a *App) submitScore(r *http.Request, body []byte) (any, error) {
	ctx := r.Context()
	p, err := a.auth(ctx, r)
	if err != nil {
		return nil, err
	}
	var q scoreReq
	if json.Unmarshal(body, &q) != nil || q.SID == "" || len(q.SID) > 64 || !validBoard(q.Board) || len(q.Day) > 16 {
		return nil, errf(400, "bad_body")
	}
	now := a.now()
	played := time.Unix(q.PlayedAt, 0)
	status := a.validateScore(&q, played, now)

	tx, err := a.db.Begin(ctx)
	if err != nil {
		return nil, err
	}
	defer tx.Rollback(ctx)
	// Oyuncu satırı kilitlenir: aynı oyuncunun sonuçları sırayla işlenir.
	locked, err := scanPlayer(tx.QueryRow(ctx, `SELECT `+playerCols+` FROM players WHERE id = $1 FOR UPDATE`, p.ID))
	if err != nil {
		return nil, err
	}
	counts := status == "ok" || status == "suspicious"
	if counts && locked.Banned {
		status, counts = "banned", false
	}
	if counts {
		var n int
		if err := tx.QueryRow(ctx,
			`SELECT count(*) FROM scores WHERE player_id = $1 AND created_at > $2 AND status IN ('counted','suspicious')`,
			p.ID, now.Add(-time.Hour)).Scan(&n); err != nil {
			return nil, err
		}
		if n >= MaxScoresPerHour {
			status, counts = "rejected:rate", false
		}
	}
	stored := status
	if status == "ok" {
		stored = "counted"
	}
	tag, err := tx.Exec(ctx,
		`INSERT INTO scores (player_id, sid, board, value, duration, played_at, status, created_at, level)
		 VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9) ON CONFLICT (player_id, sid) DO NOTHING`,
		p.ID, q.SID, q.Board, q.Value, q.Duration, played, stored, now, q.Level)
	if err != nil {
		return nil, err
	}
	if tag.RowsAffected() == 0 {
		return map[string]any{"status": "duplicate"}, nil
	}
	if counts {
		if err := a.applyScore(ctx, tx, p.ID, &q, now); err != nil {
			return nil, err
		}
		if q.Hero >= 0 && q.Hero < 32 && q.Hero != locked.Hero {
			if _, err := tx.Exec(ctx, `UPDATE players SET hero = $2 WHERE id = $1`, p.ID, q.Hero); err != nil {
				return nil, err
			}
		}
	}
	if err := tx.Commit(ctx); err != nil {
		return nil, err
	}
	if counts {
		return map[string]any{"status": "counted"}, nil
	}
	return map[string]any{"status": status}, nil
}

func sortValue(board string, v int64) int64 {
	if BoardDefs[board].Asc {
		return -v
	}
	return v
}

// applyScore: sıralamanın açık olduğu her dönemde oyuncunun en iyi sonucu güncellenir. Sonuç, sunucuya
// ulaştığı anın dönemine yazılır (bekletilmiş sonuçlar kapanmış dönemlere eklenemez).
func (a *App) applyScore(ctx context.Context, tx pgx.Tx, pid int64, q *scoreReq, now time.Time) error {
	if BoardDefs[q.Board].SumByLevel {
		return a.applyLevelScore(ctx, tx, pid, q, now)
	}
	s := sortValue(q.Board, q.Value)
	for _, per := range BoardDefs[q.Board].Periods {
		if _, err := tx.Exec(ctx, `INSERT INTO board_entries (board, period, pkey, player_id, value, sort, at) VALUES ($1,$2,$3,$4,$5,$6,$7)
			ON CONFLICT (board, period, pkey, player_id) DO UPDATE SET value = EXCLUDED.value, sort = EXCLUDED.sort, at = EXCLUDED.at
			WHERE EXCLUDED.sort > board_entries.sort`,
			q.Board, per, periodKey(per, now), pid, q.Value, s, now); err != nil {
			return err
		}
	}
	return nil
}

// applyLevelScore: toplamlı sıralama (campaign). Level'in dönemdeki en iyisi artarsa yalnızca fark eklenir;
// aynı level'i tekrar tekrar oynamak toplamı şişirmez, daha iyi oynamak artırır.
func (a *App) applyLevelScore(ctx context.Context, tx pgx.Tx, pid int64, q *scoreReq, now time.Time) error {
	for _, per := range BoardDefs[q.Board].Periods {
		key := periodKey(per, now)
		var best int64
		err := tx.QueryRow(ctx, `SELECT best FROM level_best WHERE board=$1 AND period=$2 AND pkey=$3 AND player_id=$4 AND level=$5`,
			q.Board, per, key, pid, q.Level).Scan(&best)
		if err != nil && !errors.Is(err, pgx.ErrNoRows) {
			return err
		}
		if q.Value <= best {
			continue
		}
		if _, err := tx.Exec(ctx, `INSERT INTO level_best (board, period, pkey, player_id, level, best) VALUES ($1,$2,$3,$4,$5,$6)
			ON CONFLICT (board, period, pkey, player_id, level) DO UPDATE SET best = EXCLUDED.best`,
			q.Board, per, key, pid, q.Level, q.Value); err != nil {
			return err
		}
		d := q.Value - best
		if _, err := tx.Exec(ctx, `INSERT INTO board_entries (board, period, pkey, player_id, value, sort, at) VALUES ($1,$2,$3,$4,$5,$5,$6)
			ON CONFLICT (board, period, pkey, player_id) DO UPDATE SET value = board_entries.value + $5, sort = board_entries.sort + $5, at = EXCLUDED.at`,
			q.Board, per, key, pid, d, now); err != nil {
			return err
		}
	}
	return nil
}

// ---------- sıralama ----------

type entry struct {
	Rank   int            `json:"rank"`
	Name   string         `json:"name"`
	Value  int64          `json:"value"`
	Hero   int            `json:"hero"`
	Badges map[string]int `json:"badges"`
	Me     bool           `json:"me,omitempty"`
}

func (a *App) topEntries(ctx context.Context, board, per, key string, limit int, meID int64) ([]entry, error) {
	rows, err := a.db.Query(ctx, `SELECT e.player_id, p.name, e.value, p.hero, p.gold, p.silver, p.bronze
		FROM board_entries e JOIN players p ON p.id = e.player_id
		WHERE e.board=$1 AND e.period=$2 AND e.pkey=$3 AND NOT p.banned
		ORDER BY e.sort DESC, e.at ASC, e.player_id ASC LIMIT $4`, board, per, key, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []entry{}
	for rows.Next() {
		var id int64
		var e entry
		var g, s, b int
		if err := rows.Scan(&id, &e.Name, &e.Value, &e.Hero, &g, &s, &b); err != nil {
			return nil, err
		}
		e.Rank = len(out) + 1
		e.Badges = map[string]int{"g": g, "s": s, "b": b}
		e.Me = id == meID
		out = append(out, e)
	}
	return out, rows.Err()
}

func (a *App) board(r *http.Request, _ []byte) (any, error) {
	ctx := r.Context()
	p, err := a.auth(ctx, r)
	if err != nil {
		return nil, err
	}
	board, per := r.URL.Query().Get("board"), r.URL.Query().Get("period")
	if !validBoard(board) || !validPeriod(per) || !boardHas(board, per) {
		return nil, errf(400, "bad_query")
	}
	limit := BoardLimit
	if l, err := strconv.Atoi(r.URL.Query().Get("limit")); err == nil && l > 0 && l < BoardLimit {
		limit = l
	}
	now := a.now()
	key := periodKey(per, now)
	top, err := a.topEntries(ctx, board, per, key, limit, p.ID)
	if err != nil {
		return nil, err
	}
	var me *entry
	var myVal, mySort int64
	var myAt time.Time
	err = a.db.QueryRow(ctx, `SELECT value, sort, at FROM board_entries WHERE board=$1 AND period=$2 AND pkey=$3 AND player_id=$4`,
		board, per, key, p.ID).Scan(&myVal, &mySort, &myAt)
	if err == nil && !p.Banned {
		var ahead int
		if err := a.db.QueryRow(ctx, `SELECT count(*) FROM board_entries e JOIN players pl ON pl.id = e.player_id
			WHERE e.board=$1 AND e.period=$2 AND e.pkey=$3 AND NOT pl.banned
			AND (e.sort > $4 OR (e.sort = $4 AND (e.at < $5 OR (e.at = $5 AND e.player_id < $6))))`,
			board, per, key, mySort, myAt, p.ID).Scan(&ahead); err != nil {
			return nil, err
		}
		me = &entry{Rank: ahead + 1, Name: p.Name, Value: myVal, Hero: p.Hero, Badges: badges(p), Me: true}
	} else if err != nil && !errors.Is(err, pgx.ErrNoRows) {
		return nil, err
	}
	var total int
	if err := a.db.QueryRow(ctx, `SELECT count(*) FROM board_entries WHERE board=$1 AND period=$2 AND pkey=$3`,
		board, per, key).Scan(&total); err != nil {
		return nil, err
	}
	// Bir önceki dönemin ödül alan ilk 3'ü ("dünün şampiyonları")
	prev, err := a.prevWinners(ctx, board, per, prevKey(per, now))
	if err != nil {
		return nil, err
	}
	rc := RewardCoins[per]
	return map[string]any{
		"board": board, "period": per, "key": key, "asc": BoardDefs[board].Asc,
		"ends_in": int(periodEnd(per, now).Sub(now).Seconds()),
		"entries": top, "me": me, "total": total,
		"rewards":     []int{rc[0], rc[1], rc[2]},
		"min_players": MinPlayersForReward,
		"prev":        prev,
	}, nil
}

func (a *App) prevWinners(ctx context.Context, board, per, key string) ([]entry, error) {
	rows, err := a.db.Query(ctx, `SELECT w.rank, p.name, w.value, p.hero, p.gold, p.silver, p.bronze FROM rewards w JOIN players p ON p.id = w.player_id
		WHERE w.board=$1 AND w.period=$2 AND w.pkey=$3 ORDER BY w.rank`, board, per, key)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []entry{}
	for rows.Next() {
		var e entry
		var g, s, b int
		if err := rows.Scan(&e.Rank, &e.Name, &e.Value, &e.Hero, &g, &s, &b); err != nil {
			return nil, err
		}
		e.Badges = map[string]int{"g": g, "s": s, "b": b}
		out = append(out, e)
	}
	return out, rows.Err()
}

// ---------- dönem sonu sonuçları ----------

type resultOut struct {
	Board  string `json:"board"`
	Period string `json:"period"`
	Key    string `json:"key"`
	Rank   int    `json:"rank"`
	Total  int    `json:"total"`
	Value  int64  `json:"value"`
	Coins  int    `json:"coins"`
	Medal  string `json:"medal,omitempty"` // gold | silver | bronze
}

// results: oyuncunun son görmesinden (results_seen_at) sonra kapanan dönemlerde, katıldığı her sıralamadaki
// son sırası. Oyun menüde bir kez gösterir, sonra /v1/results/ack ile "upto" (dönen en son kapanış anı) onaylar.
func (a *App) results(r *http.Request, _ []byte) (any, error) {
	ctx := r.Context()
	p, err := a.auth(ctx, r)
	if err != nil {
		return nil, err
	}
	var seen time.Time
	if err := a.db.QueryRow(ctx, `SELECT results_seen_at FROM players WHERE id=$1`, p.ID).Scan(&seen); err != nil {
		return nil, err
	}
	rows, err := a.db.Query(ctx, `SELECT e.board, e.period, e.pkey, e.sort, e.at, f.done_at
		FROM board_entries e JOIN finalized f ON f.period = e.period AND f.pkey = e.pkey
		WHERE e.player_id = $1 AND f.done_at > $2 ORDER BY f.done_at DESC, e.period, e.board LIMIT 16`, p.ID, seen)
	if err != nil {
		return nil, err
	}
	type mine struct {
		board, period, key string
		sort               int64
		at, done           time.Time
	}
	var list []mine
	for rows.Next() {
		var m mine
		if err := rows.Scan(&m.board, &m.period, &m.key, &m.sort, &m.at, &m.done); err != nil {
			rows.Close()
			return nil, err
		}
		list = append(list, m)
	}
	rows.Close()
	out := []resultOut{}
	upto := seen
	medals := []string{"gold", "silver", "bronze"}
	for _, m := range list {
		if m.done.After(upto) {
			upto = m.done
		}
		var ahead, total int
		if err := a.db.QueryRow(ctx, `SELECT
			count(*) FILTER (WHERE e.sort > $4 OR (e.sort = $4 AND (e.at < $5 OR (e.at = $5 AND e.player_id < $6)))),
			count(*)
			FROM board_entries e JOIN players pl ON pl.id = e.player_id
			WHERE e.board=$1 AND e.period=$2 AND e.pkey=$3 AND NOT pl.banned`,
			m.board, m.period, m.key, m.sort, m.at, p.ID).Scan(&ahead, &total); err != nil {
			return nil, err
		}
		res := resultOut{Board: m.board, Period: m.period, Key: m.key, Rank: ahead + 1, Total: total, Value: m.sort}
		if BoardDefs[m.board].Asc {
			res.Value = -m.sort
		}
		var coins, rank int
		err := a.db.QueryRow(ctx, `SELECT coins, rank FROM rewards WHERE player_id=$1 AND board=$2 AND period=$3 AND pkey=$4`,
			p.ID, m.board, m.period, m.key).Scan(&coins, &rank)
		if err == nil {
			res.Coins = coins
			if rank >= 1 && rank <= 3 {
				res.Medal = medals[rank-1]
			}
		} else if !errors.Is(err, pgx.ErrNoRows) {
			return nil, err
		}
		out = append(out, res)
	}
	return map[string]any{"results": out, "upto": upto.UTC().Format(time.RFC3339Nano)}, nil
}

func (a *App) ackResults(r *http.Request, body []byte) (any, error) {
	ctx := r.Context()
	p, err := a.auth(ctx, r)
	if err != nil {
		return nil, err
	}
	var req struct {
		Upto string `json:"upto"`
	}
	if json.Unmarshal(body, &req) != nil {
		return nil, errf(400, "bad_body")
	}
	t, err := time.Parse(time.RFC3339Nano, req.Upto)
	if err != nil {
		return nil, errf(400, "bad_body")
	}
	if t.After(a.now()) {
		t = a.now()
	}
	_, err = a.db.Exec(ctx, `UPDATE players SET results_seen_at = $2 WHERE id = $1 AND results_seen_at < $2`, p.ID, t)
	return map[string]any{"ok": true}, err
}

// ---------- ödüller ----------

type rewardOut struct {
	ID     int64  `json:"id"`
	Board  string `json:"board"`
	Period string `json:"period"`
	Key    string `json:"key"`
	Rank   int    `json:"rank"`
	Coins  int    `json:"coins"`
	Value  int64  `json:"value"`
}

// Oyun önce coin'i verip kaydeder, sonra /v1/rewards/ack ile onaylar. Onay ulaşmazsa ödül tekrar gelir;
// oyun verdiği ödül kimliklerini sakladığı için iki kez vermez.
func (a *App) rewards(r *http.Request, _ []byte) (any, error) {
	ctx := r.Context()
	p, err := a.auth(ctx, r)
	if err != nil {
		return nil, err
	}
	rows, err := a.db.Query(ctx, `SELECT id, board, period, pkey, rank, coins, value FROM rewards
		WHERE player_id=$1 AND acked_at IS NULL ORDER BY id LIMIT 50`, p.ID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []rewardOut{}
	for rows.Next() {
		var x rewardOut
		if err := rows.Scan(&x.ID, &x.Board, &x.Period, &x.Key, &x.Rank, &x.Coins, &x.Value); err != nil {
			return nil, err
		}
		out = append(out, x)
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	return map[string]any{"rewards": out, "badges": badges(p)}, nil
}

func (a *App) ackRewards(r *http.Request, body []byte) (any, error) {
	ctx := r.Context()
	p, err := a.auth(ctx, r)
	if err != nil {
		return nil, err
	}
	var req struct {
		IDs []int64 `json:"ids"`
	}
	if json.Unmarshal(body, &req) != nil || len(req.IDs) > 100 {
		return nil, errf(400, "bad_body")
	}
	tag, err := a.db.Exec(ctx, `UPDATE rewards SET acked_at = now() WHERE player_id=$1 AND id = ANY($2) AND acked_at IS NULL`, p.ID, req.IDs)
	if err != nil {
		return nil, err
	}
	return map[string]any{"acked": tag.RowsAffected()}, nil
}

func (a *App) health(r *http.Request, _ []byte) (any, error) {
	if err := a.db.Ping(r.Context()); err != nil {
		return nil, err
	}
	return map[string]any{"ok": true}, nil
}

func (a *App) Routes() http.Handler {
	m := http.NewServeMux()
	m.HandleFunc("GET /v1/health", a.handle(a.health))
	m.HandleFunc("POST /v1/register", a.handle(a.register))
	m.HandleFunc("GET /v1/me", a.handle(a.me))
	m.HandleFunc("POST /v1/name", a.handle(a.rename))
	m.HandleFunc("POST /v1/scores", a.handle(a.submitScore))
	m.HandleFunc("GET /v1/board", a.handle(a.board))
	m.HandleFunc("GET /v1/rewards", a.handle(a.rewards))
	m.HandleFunc("POST /v1/rewards/ack", a.handle(a.ackRewards))
	m.HandleFunc("GET /v1/results", a.handle(a.results))
	m.HandleFunc("POST /v1/results/ack", a.handle(a.ackResults))
	return m
}
