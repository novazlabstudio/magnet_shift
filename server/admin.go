package main

import (
	"encoding/json"
	"errors"
	"net/http"

	"github.com/jackc/pgx/v5"
)

// Yönetici uçları yalnızca sunucunun içinden (127.0.0.1:8091) erişilebilir; dışarıya hiç açılmaz.
// Kullanım (sunucuda): curl -s localhost:8091/admin/stats
//   curl -s -XPOST localhost:8091/admin/ban -d '{"name":"KötüAd"}'

func (a *App) findByName(r *http.Request, body []byte) (int64, error) {
	var req struct {
		Name string `json:"name"`
	}
	if json.Unmarshal(body, &req) != nil || req.Name == "" {
		return 0, errf(400, "bad_body")
	}
	var id int64
	err := a.db.QueryRow(r.Context(), `SELECT id FROM players WHERE name_key = $1`, nameKey(req.Name)).Scan(&id)
	if errors.Is(err, pgx.ErrNoRows) {
		return 0, errf(404, "not_found")
	}
	return id, err
}

// ban: oyuncu yasaklanır; açık dönemlerdeki puanları silinir (kapanmış dönemlerin ödülleri geri alınmaz).
func (a *App) adminBan(r *http.Request, body []byte) (any, error) {
	id, err := a.findByName(r, body)
	if err != nil {
		return nil, err
	}
	if _, err := a.db.Exec(r.Context(), `UPDATE players SET banned = true WHERE id = $1`, id); err != nil {
		return nil, err
	}
	n := int64(0)
	for _, per := range Periods {
		key := periodKey(per, a.now())
		tag, err := a.db.Exec(r.Context(), `DELETE FROM board_entries WHERE player_id=$1 AND period=$2 AND pkey=$3`, id, per, key)
		if err != nil {
			return nil, err
		}
		n += tag.RowsAffected()
		if _, err := a.db.Exec(r.Context(), `DELETE FROM level_best WHERE player_id=$1 AND period=$2 AND pkey=$3`, id, per, key); err != nil {
			return nil, err
		}
	}
	return map[string]any{"banned": id, "removed_entries": n}, nil
}

func (a *App) adminUnban(r *http.Request, body []byte) (any, error) {
	id, err := a.findByName(r, body)
	if err != nil {
		return nil, err
	}
	_, err = a.db.Exec(r.Context(), `UPDATE players SET banned = false WHERE id = $1`, id)
	return map[string]any{"unbanned": id}, err
}

// reset_name: uygunsuz ad otomatik bir Player-xxxxx adıyla değiştirilir.
func (a *App) adminResetName(r *http.Request, body []byte) (any, error) {
	id, err := a.findByName(r, body)
	if err != nil {
		return nil, err
	}
	for try := 0; try < 20; try++ {
		name := autoName()
		_, err := a.db.Exec(r.Context(), `UPDATE players SET name=$2, name_key=$3, custom_name=false WHERE id=$1`, id, name, nameKey(name))
		if isUnique(err) {
			continue
		}
		return map[string]any{"name": name}, err
	}
	return nil, errors.New("ad üretilemedi")
}

func (a *App) adminStats(r *http.Request, _ []byte) (any, error) {
	ctx := r.Context()
	out := map[string]any{}
	q := map[string]string{
		"players":         `SELECT count(*) FROM players`,
		"players_24h":     `SELECT count(*) FROM players WHERE last_seen > now() - interval '24 hours'`,
		"scores_24h":      `SELECT count(*) FROM scores WHERE created_at > now() - interval '24 hours'`,
		"rejected_24h":    `SELECT count(*) FROM scores WHERE created_at > now() - interval '24 hours' AND status LIKE 'rejected%'`,
		"suspicious_7d":   `SELECT count(*) FROM scores WHERE created_at > now() - interval '7 days' AND status = 'suspicious'`,
		"unacked_rewards": `SELECT count(*) FROM rewards WHERE acked_at IS NULL`,
		"banned":          `SELECT count(*) FROM players WHERE banned`,
	}
	for k, s := range q {
		var n int64
		if err := a.db.QueryRow(ctx, s).Scan(&n); err != nil {
			return nil, err
		}
		out[k] = n
	}
	return out, nil
}

// suspicious: son 7 günün şüpheli/reddedilen sonuçları, oyuncu adına göre.
func (a *App) adminSuspicious(r *http.Request, _ []byte) (any, error) {
	rows, err := a.db.Query(r.Context(), `SELECT p.name, r.board, r.value, r.duration, r.status, r.created_at
		FROM scores r JOIN players p ON p.id = r.player_id
		WHERE r.created_at > now() - interval '7 days' AND (r.status = 'suspicious' OR r.status LIKE 'rejected%')
		ORDER BY r.created_at DESC LIMIT 200`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []map[string]any{}
	for rows.Next() {
		var name, board, status string
		var score int64
		var dur float64
		var at any
		if err := rows.Scan(&name, &board, &score, &dur, &status, &at); err != nil {
			return nil, err
		}
		out = append(out, map[string]any{"name": name, "board": board, "value": score, "duration": dur, "status": status, "at": at})
	}
	return out, rows.Err()
}

func (a *App) AdminRoutes() http.Handler {
	m := http.NewServeMux()
	// Yönetici isteklerinde imza denetimi yok (yalnızca yerel erişim).
	plain := func(fn func(r *http.Request, body []byte) (any, error)) http.HandlerFunc {
		return a.handleSig(fn, false)
	}
	m.HandleFunc("GET /admin/stats", plain(a.adminStats))
	m.HandleFunc("GET /admin/suspicious", plain(a.adminSuspicious))
	m.HandleFunc("POST /admin/ban", plain(a.adminBan))
	m.HandleFunc("POST /admin/unban", plain(a.adminUnban))
	m.HandleFunc("POST /admin/reset_name", plain(a.adminResetName))
	return m
}
