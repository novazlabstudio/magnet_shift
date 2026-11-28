// Magnet Shift — çevrimiçi sıralama sunucusu (api.novazlabstudio.com/magnetshift/).
// Ortam değişkenleri: DATABASE_URL (zorunlu), LISTEN, ADMIN_LISTEN, SIGNING_KEY, TRUST_PROXY.
package main

import (
	"context"
	"log"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"
)

func main() {
	cfg := configFromEnv()
	if cfg.DatabaseURL == "" {
		log.Fatal("DATABASE_URL gerekli")
	}
	if cfg.SigningKey == "" {
		log.Print("UYARI: SIGNING_KEY boş — istek imzaları denetlenmiyor")
	}
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	db, err := pgxpool.New(ctx, cfg.DatabaseURL)
	if err != nil {
		log.Fatal(err)
	}
	defer db.Close()
	if err := migrate(ctx, db); err != nil {
		log.Fatal(err)
	}
	app := NewApp(cfg, db)
	go app.backgroundLoop(ctx)

	pub := &http.Server{Addr: cfg.Listen, Handler: app.Routes(), ReadHeaderTimeout: 10 * time.Second, ReadTimeout: 15 * time.Second, WriteTimeout: 15 * time.Second}
	adm := &http.Server{Addr: cfg.AdminListen, Handler: app.AdminRoutes(), ReadHeaderTimeout: 10 * time.Second}
	go func() {
		log.Printf("API %s, yönetici %s", cfg.Listen, cfg.AdminListen)
		if err := pub.ListenAndServe(); err != http.ErrServerClosed {
			log.Fatal(err)
		}
	}()
	go func() {
		if err := adm.ListenAndServe(); err != http.ErrServerClosed {
			log.Fatal(err)
		}
	}()
	<-ctx.Done()
	sctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	pub.Shutdown(sctx)
	adm.Shutdown(sctx)
}
