// Command neoaccess runs the NeoAccess server (`neoaccess serve`) and manages
// the local installation (`neoaccess help`).
package main

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/NeoLabs-Systems/neoaccess/internal/app"
	"github.com/NeoLabs-Systems/neoaccess/internal/config"
	"github.com/NeoLabs-Systems/neoaccess/internal/manager"
	"github.com/NeoLabs-Systems/neolabs-go/httpx"
	"github.com/NeoLabs-Systems/neolabs-go/runtimecfg"
)

var version = "0.1.0-dev"

func main() {
	runtimecfg.HardenProcess()
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	if err := manager.Run(ctx, os.Args[1:], manager.Options{
		Version: version,
		Serve:   serve,
	}); err != nil {
		fmt.Fprintf(os.Stderr, "error: %v\n", err)
		os.Exit(1)
	}
}

func serve(ctx context.Context) error {
	log := slog.New(slog.NewTextHandler(os.Stdout, &slog.HandlerOptions{Level: slog.LevelInfo}))

	cfg, err := config.Load(version)
	if err != nil {
		return fmt.Errorf("load configuration: %w", err)
	}

	application, err := app.New(ctx, cfg, log)
	if err != nil {
		return fmt.Errorf("initialize NeoAccess: %w", err)
	}
	defer application.Close()

	srv := httpx.NewServer(cfg.Addr, application.Handler, log)

	errc := make(chan error, 1)
	go func() {
		log.Info("NeoAccess server listening", "addr", cfg.Addr, "version", version)
		errc <- srv.ListenAndServe()
	}()

	select {
	case err := <-errc:
		if !errors.Is(err, http.ErrServerClosed) {
			return err
		}
	case <-ctx.Done():
		log.Info("shutting down NeoAccess")
		shutdownCtx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		defer cancel()
		if err := srv.Shutdown(shutdownCtx); err != nil {
			return err
		}
	}
	return nil
}
