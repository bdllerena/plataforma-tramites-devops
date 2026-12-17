# syntax=docker/dockerfile:1

# ---- Etapa 1: build ----
# Bases fijadas por digest (el tag queda por legibilidad). Dependabot abre un PR
# cuando hay un digest nuevo, para no congelar vulnerabilidades.
FROM golang:1.27-alpine@sha256:5f45016684b61f62471a0fb44e9f5db16a4583df2cd2897c8e601123415c124d AS build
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
FROM gcr.io/distroless/static-debian12:nonroot@sha256:afa5c872c891853ca7fcf1f12c3edb23f7eeef36189728842dd51042ff57f7ab
COPY --from=build /out/tramites /tramites
# UID numérico: verificable por el host (runAsNonRoot) y por hadolint DL3066.
USER 65532:65532
EXPOSE 8080
ENTRYPOINT ["/tramites"]
