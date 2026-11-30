package main

import (
	"context"
	"fmt"

	"github.com/jackc/pgx/v5/pgxpool"
)

// Şema sürümleri sırayla uygulanır; uygulanan sürüm schema_version tablosunda tutulur.
// Yeni değişiklik = listenin SONUNA yeni bir eleman (eskiler asla değiştirilmez).
var migrations = []string{
	`CREATE TABLE players (
		id              BIGSERIAL PRIMARY KEY,
		token_hash      BYTEA NOT NULL UNIQUE,
		name            TEXT NOT NULL,
		name_key        TEXT NOT NULL UNIQUE,
		custom_name     BOOLEAN NOT NULL DEFAULT false,
		name_changed_at TIMESTAMPTZ,
		banned          BOOLEAN NOT NULL DEFAULT false,
		gold            INT NOT NULL DEFAULT 0,
		silver          INT NOT NULL DEFAULT 0,
		bronze          INT NOT NULL DEFAULT 0,
		hero            INT NOT NULL DEFAULT 0,
		lang            TEXT NOT NULL DEFAULT '',
		app_version     TEXT NOT NULL DEFAULT '',
		created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
		last_seen       TIMESTAMPTZ NOT NULL DEFAULT now()
	);
	CREATE TABLE scores (
		id          BIGSERIAL PRIMARY KEY,
		player_id   BIGINT NOT NULL REFERENCES players(id) ON DELETE CASCADE,
		sid         TEXT NOT NULL,
		board       TEXT NOT NULL,
		value       BIGINT NOT NULL,
		duration    REAL NOT NULL,
		played_at   TIMESTAMPTZ NOT NULL,
		status      TEXT NOT NULL,
		created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
		UNIQUE (player_id, sid)
	);
	CREATE INDEX scores_player_created ON scores (player_id, created_at);
	CREATE INDEX scores_status ON scores (status, created_at);
	CREATE TABLE board_entries (
		board      TEXT NOT NULL,
		period     TEXT NOT NULL,
		pkey       TEXT NOT NULL,
		player_id  BIGINT NOT NULL REFERENCES players(id) ON DELETE CASCADE,
		value      BIGINT NOT NULL,
		sort       BIGINT NOT NULL,
		at         TIMESTAMPTZ NOT NULL,
		PRIMARY KEY (board, period, pkey, player_id)
	);
	CREATE INDEX board_rank ON board_entries (board, period, pkey, sort DESC, at ASC, player_id ASC);
	CREATE TABLE finalized (
		period  TEXT NOT NULL,
		pkey    TEXT NOT NULL,
		done_at TIMESTAMPTZ NOT NULL DEFAULT now(),
		PRIMARY KEY (period, pkey)
	);
	CREATE TABLE rewards (
		id         BIGSERIAL PRIMARY KEY,
		player_id  BIGINT NOT NULL REFERENCES players(id) ON DELETE CASCADE,
		board      TEXT NOT NULL,
		period     TEXT NOT NULL,
		pkey       TEXT NOT NULL,
		rank       INT NOT NULL,
		coins      INT NOT NULL,
		value      BIGINT NOT NULL,
		created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
		acked_at   TIMESTAMPTZ,
		UNIQUE (board, period, pkey, rank)
	);
	CREATE INDEX rewards_player ON rewards (player_id, acked_at);`,
	// 2: normal oyun (campaign) sıralaması: level başına dönem içi en iyi puan
	`ALTER TABLE scores ADD COLUMN level INT NOT NULL DEFAULT 0;
	CREATE TABLE level_best (
		board     TEXT NOT NULL,
		period    TEXT NOT NULL,
		pkey      TEXT NOT NULL,
		player_id BIGINT NOT NULL REFERENCES players(id) ON DELETE CASCADE,
		level     INT NOT NULL,
		best      BIGINT NOT NULL,
		PRIMARY KEY (board, period, pkey, player_id, level)
	);`,
	// 3: dönem sonu sonuçlarının oyuncuya bir kez gösterilmesi (bu andan sonra kapanan dönemler gösterilir)
	`ALTER TABLE players ADD COLUMN results_seen_at TIMESTAMPTZ NOT NULL DEFAULT now();
	CREATE INDEX finalized_done ON finalized (done_at);`,
}

func migrate(ctx context.Context, db *pgxpool.Pool) error {
	if _, err := db.Exec(ctx, `CREATE TABLE IF NOT EXISTS schema_version (v INT NOT NULL)`); err != nil {
		return err
	}
	var v int
	if err := db.QueryRow(ctx, `SELECT COALESCE(MAX(v), 0) FROM schema_version`).Scan(&v); err != nil {
		return err
	}
	for i := v; i < len(migrations); i++ {
		tx, err := db.Begin(ctx)
		if err != nil {
			return err
		}
		if _, err := tx.Exec(ctx, migrations[i]); err != nil {
			tx.Rollback(ctx)
			return fmt.Errorf("şema %d: %w", i+1, err)
		}
		if _, err := tx.Exec(ctx, `INSERT INTO schema_version (v) VALUES ($1)`, i+1); err != nil {
			tx.Rollback(ctx)
			return err
		}
		if err := tx.Commit(ctx); err != nil {
			return err
		}
	}
	return nil
}
