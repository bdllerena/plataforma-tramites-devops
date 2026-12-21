// Command tramites expone la API de consulta de estado de trámite.
//
// Endpoints:
//
//	GET /health                 -> liveness/readiness, sin autenticación
//	GET /v1/tramites/{numero}   -> estado del trámite, requiere header X-API-Key
//
// La API_KEY llega como variable de entorno. En Cloud Run la inyecta
// Secret Manager (ver infra/cloudrun.tf); nunca vive en el repositorio.
package main

import (
	"context"
	"crypto/subtle"
	"encoding/json"
	"errors"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"regexp"
	"syscall"
	"time"
)

// version se sobrescribe en build: -ldflags "-X main.version=<sha>".
var version = "dev"

// Tramite es la respuesta pública de un trámite.
type Tramite struct {
	Numero        string `json:"numero"`
	Tipo          string `json:"tipo"`
	Estado        string `json:"estado"`
	UltimaEtapa   string `json:"ultima_etapa"`
	Actualizacion string `json:"actualizado"`
}

// store simula la base de datos. Lo que se evalúa es la plataforma.
var store = map[string]Tramite{
	"TR-2026-000001": {"TR-2026-000001", "Licencia de conducir", "EN_REVISION", "Validación de documentos", "2026-12-15"},
	"TR-2026-000002": {"TR-2026-000002", "Partida de nacimiento", "APROBADO", "Listo para retirar", "2026-12-16"},
	"TR-2026-000003": {"TR-2026-000003", "Pasaporte", "OBSERVADO", "Falta comprobante de pago", "2026-12-14"},
}

var numeroValido = regexp.MustCompile(`^TR-\d{4}-\d{6}$`)

func main() {
	logger := slog.New(slog.NewJSONHandler(os.Stdout, &slog.HandlerOptions{
		// Cloud Logging reconoce "severity" y "message".
		ReplaceAttr: func(_ []string, a slog.Attr) slog.Attr {
			switch a.Key {
			case slog.LevelKey:
				a.Key = "severity"
			case slog.MessageKey:
				a.Key = "message"
			}
			return a
		},
	}))
	slog.SetDefault(logger)

	apiKey := os.Getenv("API_KEY")
	if apiKey == "" {
		slog.Warn("API_KEY no configurada: /v1/tramites responderá 503")
	}

	port := os.Getenv("PORT")
	if port == "" {
		port = "8080"
	}

	srv := &http.Server{
		Addr:              ":" + port,
		Handler:           newMux(apiKey),
		ReadHeaderTimeout: 5 * time.Second,
		ReadTimeout:       10 * time.Second,
		WriteTimeout:      10 * time.Second,
		IdleTimeout:       60 * time.Second,
	}

	go func() {
		slog.Info("servidor iniciado", "port", port, "version", version)
		if err := srv.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			slog.Error("servidor detenido", "error", err)
			os.Exit(1)
		}
	}()

	// Cloud Run envía SIGTERM antes de apagar la instancia.
	stop := make(chan os.Signal, 1)
	signal.Notify(stop, syscall.SIGTERM, syscall.SIGINT)
	<-stop
	ctx, cancel := context.WithTimeout(context.Background(), 8*time.Second)
	defer cancel()
	if err := srv.Shutdown(ctx); err != nil {
		slog.Error("shutdown", "error", err)
	}
	slog.Info("servidor apagado")
}

func newMux(apiKey string) *http.ServeMux {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /health", func(w http.ResponseWriter, _ *http.Request) {
		writeJSON(w, http.StatusOK, map[string]any{
			"status":  "ok",
			"version": version,
			// Solo indica si el secreto se cargó; nunca se expone el valor.
			"api_key_configurada": apiKey != "",
		})
	})
	mux.Handle("GET /v1/tramites-nules/{numero}", requireAPIKey(apiKey, http.HandlerFunc(getTramite)))
	return mux
}

func requireAPIKey(apiKey string, next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if apiKey == "" {
			writeJSON(w, http.StatusServiceUnavailable, errorBody("servicio sin configurar"))
			return
		}
		got := r.Header.Get("X-API-Key")
		if subtle.ConstantTimeCompare([]byte(got), []byte(apiKey)) != 1 {
			writeJSON(w, http.StatusUnauthorized, errorBody("API key inválida"))
			return
		}
		next.ServeHTTP(w, r)
	})
}

func getTramite(w http.ResponseWriter, r *http.Request) {
	numero := r.PathValue("numero")
	if !numeroValido.MatchString(numero) {
		writeJSON(w, http.StatusBadRequest, errorBody("formato esperado: TR-AAAA-NNNNNN"))
		return
	}
	t, ok := store[numero]
	if !ok {
		writeJSON(w, http.StatusNotFound, errorBody("trámite no encontrado"))
		return
	}
	writeJSON(w, http.StatusOK, t)
}

func errorBody(msg string) map[string]string { return map[string]string{"error": msg} }

func writeJSON(w http.ResponseWriter, status int, v any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.Header().Set("Cache-Control", "no-store")
	w.WriteHeader(status)
	if err := json.NewEncoder(w).Encode(v); err != nil {
		slog.Error("encode", "error", err)
	}
}
