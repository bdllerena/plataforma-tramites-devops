# syntax=docker/dockerfile:1

# ---- Etapa 1: build ----
FROM golang:1.27-alpine AS build
WORKDIR /src

COPY app/go.mod ./
RUN go mod download

COPY app/ ./
ARG VERSION=dev
# Binario estático (sin CGO) para correr sobre distroless/static.
RUN CGO_ENABLED=0 GOOS=linux go build \
      -trimpath \
      -ldflags="-s -w -X main.version=${VERSION}" \
      -o /out/tramites .

# ---- Etapa 2: runtime ----
# distroless sin shell ni gestor de paquetes; la variante :nonroot ya trae UID 65532.
FROM gcr.io/distroless/static-debian12:nonroot
COPY --from=build /out/tramites /tramites
# UID numérico: verificable por el host (runAsNonRoot) y por hadolint DL3066.
USER 65532:65532
EXPOSE 8080
ENTRYPOINT ["/tramites"]
