package main

import (
	"context"
	"log"
	"time"
)

// Dönem kapanışı: bitmiş ve henüz kapatılmamış her dönem için, o dönemde açık her sıralamanın ilk 3'üne
// ödül yazılır, rozet sayıları artırılır. Sunucu kapalı kalmış olsa bile açılınca kaçırılan dönemler de kapatılır.
// Aynı dönem iki kez kapatılamaz (finalized tablosu + rewards benzersizliği).
func (a *App) finalizeDue(ctx context.Context) (int, error) {
	now := a.now()
	done := 0
	for _, per := range Periods {
		cur := periodKey(per, now)
		rows, err := a.db.Query(ctx, `SELECT DISTINCT pkey FROM board_entries e WHERE period=$1 AND pkey < $2
			AND NOT EXISTS (SELECT 1 FROM finalized f WHERE f.period=e.period AND f.pkey=e.pkey) ORDER BY pkey`, per, cur)
		if err != nil {
			return done, err
		}
		var keys []string
		for rows.Next() {
			var k string
			if err := rows.Scan(&k); err != nil {
				rows.Close()
				return done, err
			}
			keys = append(keys, k)
		}
		rows.Close()
		for _, k := range keys {
			if err := a.finalizeOne(ctx, per, k); err != nil {
				return done, err
			}
			done++
		}
	}
	return done, nil
}

func (a *App) finalizeOne(ctx context.Context, per, key string) error {
	tx, err := a.db.Begin(ctx)
	if err != nil {
		return err
	}
	defer tx.Rollback(ctx)
	tag, err := tx.Exec(ctx, `INSERT INTO finalized (period, pkey, done_at) VALUES ($1,$2,$3) ON CONFLICT DO NOTHING`, per, key, a.now())
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return nil // başka bir süreç kapattı
	}
	coins := RewardCoins[per]
	medal := []string{"gold", "silver", "bronze"}
	for _, board := range BoardNames {
		if !boardHas(board, per) {
			continue
		}
		var n int
		if err := tx.QueryRow(ctx, `SELECT count(*) FROM board_entries e JOIN players p ON p.id = e.player_id
			WHERE e.board=$1 AND e.period=$2 AND e.pkey=$3 AND NOT p.banned`, board, per, key).Scan(&n); err != nil {
			return err
		}
		if n < MinPlayersForReward {
			continue
		}
		rows, err := tx.Query(ctx, `SELECT e.player_id, e.value FROM board_entries e JOIN players p ON p.id = e.player_id
			WHERE e.board=$1 AND e.period=$2 AND e.pkey=$3 AND NOT p.banned
			ORDER BY e.sort DESC, e.at ASC, e.player_id ASC LIMIT 3`, board, per, key)
		if err != nil {
			return err
		}
		type win struct {
			id  int64
			val int64
		}
		var wins []win
		for rows.Next() {
			var w win
			if err := rows.Scan(&w.id, &w.val); err != nil {
				rows.Close()
				return err
			}
			wins = append(wins, w)
		}
		rows.Close()
		for i, w := range wins {
			if _, err := tx.Exec(ctx, `INSERT INTO rewards (player_id, board, period, pkey, rank, coins, value) VALUES ($1,$2,$3,$4,$5,$6,$7)
				ON CONFLICT DO NOTHING`, w.id, board, per, key, i+1, coins[i], w.val); err != nil {
				return err
			}
			if _, err := tx.Exec(ctx, `UPDATE players SET `+medal[i]+` = `+medal[i]+` + 1 WHERE id = $1`, w.id); err != nil {
				return err
			}
		}
		log.Printf("[Kapanış] %s %s %s: %d oyuncu, %d ödül", board, per, key, n, len(wins))
	}
	return tx.Commit(ctx)
}

// cleanup: eski ayrıntılar silinir (kapanmış dönemlerin sıralama satırları ve eski sonuç kayıtları).
// Ödül kayıtları ve rozetler kalır.
func (a *App) cleanup(ctx context.Context) error {
	now := a.now()
	old := map[string]time.Time{"day": now.AddDate(0, 0, -45), "week": now.AddDate(0, 0, -120), "month": now.AddDate(-1, -6, 0), "quarter": now.AddDate(-3, 0, 0)}
	for per, t := range old {
		if _, err := a.db.Exec(ctx, `DELETE FROM board_entries WHERE period=$1 AND pkey < $2`, per, periodKey(per, t)); err != nil {
			return err
		}
		if _, err := a.db.Exec(ctx, `DELETE FROM level_best WHERE period=$1 AND pkey < $2`, per, periodKey(per, t)); err != nil {
			return err
		}
	}
	_, err := a.db.Exec(ctx, `DELETE FROM scores WHERE created_at < $1`, now.AddDate(0, 0, -120))
	return err
}

func (a *App) backgroundLoop(ctx context.Context) {
	tick := time.NewTicker(time.Minute)
	defer tick.Stop()
	lastClean := time.Time{}
	for {
		if n, err := a.finalizeDue(ctx); err != nil {
			log.Printf("HATA kapanış: %v", err)
		} else if n > 0 {
			log.Printf("[Kapanış] %d dönem kapatıldı", n)
		}
		if a.now().Sub(lastClean) > 6*time.Hour {
			if err := a.cleanup(ctx); err != nil {
				log.Printf("HATA temizlik: %v", err)
			}
			lastClean = a.now()
		}
		select {
		case <-ctx.Done():
			return
		case <-tick.C:
		}
	}
}
