package main

import (
	"net/http"
	"net/http/httptest"
	"testing"
)

func TestEndpoints(t *testing.T) {
	const key = "clave-de-prueba"
	mux := newMux(key)

	cases := []struct {
		name   string
		path   string
		apiKey string
		want   int
	}{
		{"health sin key", "/health", "", http.StatusOK},
		{"tramite sin key", "/v1/tramites-nules/TR-2026-000001", "", http.StatusUnauthorized},
		{"tramite key incorrecta", "/v1/tramites-nules/TR-2026-000001", "otra", http.StatusUnauthorized},
		{"tramite existente", "/v1/tramites-nules/TR-2026-000001", key, http.StatusOK},
		{"tramite inexistente", "/v1/tramites-nules/TR-2026-999999", key, http.StatusNotFound},
		{"numero invalido", "/v1/tramites-nules/abc", key, http.StatusBadRequest},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			req := httptest.NewRequest(http.MethodGet, tc.path, nil)
			if tc.apiKey != "" {
				req.Header.Set("X-API-Key", tc.apiKey)
			}
			rec := httptest.NewRecorder()
			mux.ServeHTTP(rec, req)
			if rec.Code != tc.want {
				t.Fatalf("%s: status %d, esperado %d", tc.path, rec.Code, tc.want)
			}
		})
	}
}

func TestSinAPIKeyConfigurada(t *testing.T) {
	mux := newMux("")
	req := httptest.NewRequest(http.MethodGet, "/v1/tramites-nules/TR-2026-000001", nil)
	rec := httptest.NewRecorder()
	mux.ServeHTTP(rec, req)
	if rec.Code != http.StatusServiceUnavailable {
		t.Fatalf("status %d, esperado 503", rec.Code)
	}
}
