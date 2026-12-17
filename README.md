# Plataforma de despliegue: Consulta de estado de trámite

Prueba técnica, Líder Técnico DevOps. Plataforma mínima en GCP para que el equipo
de desarrollo despliegue sin pedir ayuda a DevOps.

- **Proyecto GCP:** `devops-518015` · **Región:** `us-central1`
- **Parte B escogida:** **Opción 1: Workload Identity Federation**. El pipeline se autentica en GCP sin llaves JSON.
- **Respuestas de criterio (Parte C):** [CRITERIO.md](CRITERIO.md)

## Diagrama

```mermaid
flowchart LR
    dev[Dev] -->|feature/DEVOPS-xx| pr[Pull Request]
    pr -->|ci.yml: test, hadolint, build,<br/>tf validate, gitleaks| main[(main protegida)]
    main -->|deploy.yml| gha[GitHub Actions]
    gha -->|token OIDC| wif[WIF pool<br/>solo repo + main]
    wif -->|token corto| sa[SA github-deployer]
    sa -->|push sha-xxxx| ar[(Artifact Registry<br/>tags inmutables)]
    sa -->|deploy por digest| run[Cloud Run<br/>tramites-api]
    run -->|SA tramites-run| sm[(Secret Manager<br/>API_KEY)]
    ciudadano((Ciudadano)) -->|HTTPS| run
    tf[Terraform<br/>estado en GCS] -.-> ar & run & sm & wif & sa
    budget[Budget USD 10<br/>50/90/100 %] -.-> proyecto[proyecto]
```

## Qué hay en el repositorio

| Ruta | Qué es |
|---|---|
| `app/` | API en Go (solo stdlib): `GET /health` y `GET /v1/tramites/{numero}` (exige `X-API-Key`) |
| `Dockerfile` | Multistage `golang:1.27-alpine` → `distroless/static:nonroot` (~10 MB, sin shell, UID 65532) |
| `infra/bootstrap/` | Crea el bucket GCS del estado remoto y habilita las APIs que Terraform necesita para leer el proyecto (único stack con estado local) |
| `infra/` | Artifact Registry, Cloud Run, Secret Manager, service accounts, WIF, IAM, presupuesto |
| `.github/workflows/ci.yml` | Check obligatorio del PR: título Conventional Commit, `go vet/test`, hadolint, build, verificación no-root, **Trivy** (imagen + IaC), `terraform fmt/validate`, gitleaks |
| `.github/workflows/deploy.yml` | En merge a `main`: test → WIF → build → push `sha-<commit>` → deploy por digest → smoke test |

## Cómo desplegar desde cero

**Requisitos:** `gcloud`, `terraform >= 1.11`, `gh`, un proyecto con facturación activa y permisos de Owner en el proyecto y de Billing Account Administrator (o Costs Manager) en la cuenta de facturación.

```bash
# 0. Credenciales locales (Terraform usa ADC; nada se guarda en el repo)
gcloud auth login
gcloud auth application-default login
gcloud config set project devops-518015

# 1. Bootstrap: bucket del estado remoto
cd infra/bootstrap
terraform init
terraform apply -var="project_id=devops-518015"

# 2. Plataforma
cd ..
cp terraform.tfvars.example terraform.tfvars   # completar billing_account_id
terraform init -backend-config="bucket=devops-518015-tfstate"
terraform plan -out=tfplan
terraform apply tfplan

# 3. Variables del pipeline en GitHub (no son secretos, son identificadores)
gh variable set GCP_PROJECT_ID    --body "devops-518015"
gh variable set GCP_REGION        --body "us-central1"
gh variable set CLOUD_RUN_SERVICE --body "tramites-api"
gh variable set GAR_REPO     --body "$(terraform output -raw artifact_registry_repo)"
gh variable set WIF_PROVIDER --body "$(terraform output -raw wif_provider)"
gh variable set DEPLOYER_SA  --body "$(terraform output -raw deployer_service_account)"

# 4. Primer despliegue: cualquier merge a main, o manual
gh workflow run deploy.yml
```

El primer `apply` levanta Cloud Run con una imagen placeholder (la de ejemplo de Google, fijada por digest). Desde el primer merge, el pipeline es dueño de la imagen.

### Probar el servicio

```bash
URL=$(gcloud run services describe tramites-api --region us-central1 --format='value(status.url)')
curl -s $URL/health
# {"api_key_configurada":true,"status":"ok","version":"sha-..."}

KEY=$(gcloud secrets versions access latest --secret=tramites-api-key)
curl -s -H "X-API-Key: $KEY" $URL/v1/tramites/TR-2026-000002
# {"numero":"TR-2026-000002","tipo":"Partida de nacimiento","estado":"APROBADO",...}
```

### Dónde mirar (consola / CLI)

| Qué | CLI |
|---|---|
| Logs de la app | `gcloud logging read 'resource.type="cloud_run_revision" AND resource.labels.service_name="tramites-api"' --limit 20` |
| Revisiones | `gcloud run revisions list --service tramites-api --region us-central1` |
| Rollback | `gcloud run services update-traffic tramites-api --region us-central1 --to-revisions=<REV>=100` |
| Imágenes publicadas | `gcloud artifacts docker images list us-central1-docker.pkg.dev/devops-518015/tramites --include-tags` |
| Permisos de la SA del pipeline | `gcloud iam service-accounts get-iam-policy github-deployer@devops-518015.iam.gserviceaccount.com` |
| Quién cambió qué (auditoría) | `gcloud logging read 'logName:"cloudaudit.googleapis.com%2Factivity"' --limit 20` |
| Presupuesto | `gcloud billing budgets list --billing-account=<ID>` |

### Destruir

```bash
cd infra && terraform destroy
cd bootstrap && terraform destroy -var="project_id=devops-518015"
```

> El pool de WIF queda en *soft-delete* 30 días. Para recrearlo con el mismo ID dentro de ese plazo hay que restaurarlo (`gcloud iam workload-identity-pools undelete github-pool --location=global`) o cambiar el ID.

## Estándares aplicados

- **Trunk-based:** ramas `feature/DEVOPS-xx-...` y PR a `main`. `main` está protegida: exige PR, los 4 checks de `ci` en verde, rama actualizada e historial lineal. No admite force-push ni borrado, y la regla aplica también a administradores. El repo es **público** porque GitHub no permite branch protection en repos privados de cuentas gratuitas. De paso, los evaluadores tienen acceso de lectura.
- **Conventional Commits:** en cada commit. El repo solo permite *squash merge* y el título del PR, validado en CI, pasa a ser el commit en `main`. Las líneas `Co-Authored-By` se conservan en el cuerpo del commit.
- **Archivos mínimos:** `README.md`, `.gitignore` y `.env.example`, este último sin valores.
- **Dockerfile:** multistage, con usuario no-root. CI falla si la imagen corre como root.
- **Versiones:** imágenes con tag `sha-<12 chars>`. Artifact Registry tiene *tags inmutables* y el deploy se hace por **digest**. Las imágenes base del Dockerfile y las actions de GitHub también están fijadas por digest/SHA, y Dependabot propone las actualizaciones semanalmente mediante PR.
- **Escaneo de seguridad:** Trivy revisa la imagen (paquetes del SO y binario Go) y la configuración (Terraform + Dockerfile) en cada PR. Bloquea CRITICAL/HIGH y publica todos los hallazgos en la pestaña *Security* de GitHub. Las excepciones aceptadas están justificadas en [`.trivyignore.yaml`](.trivyignore.yaml).
- **Mínimo privilegio:** cada servicio tiene su propia service account, con roles a nivel de recurso (ver tabla).

| Identidad | Rol | Alcance |
|---|---|---|
| `github-deployer` (pipeline) | `artifactregistry.writer` | solo el repo `tramites` |
| | `run.developer` | solo el servicio `tramites-api` |
| | `iam.serviceAccountUser` | solo sobre `tramites-run` |
| | `iam.workloadIdentityUser` | solo identidades del repo `bdllerena/plataforma-tramites-devops` |
| `tramites-run` (runtime) | `secretmanager.secretAccessor` | solo el secreto `tramites-api-key` |

Ninguna identidad tiene roles a nivel de proyecto.

## Decisiones (y lo que descarté)

1. **WIF con doble barrera, en lugar de una llave JSON en GitHub Secrets.** Una llave JSON no expira, se puede copiar y hay que rotarla a mano. Con WIF el token dura una hora y está atado al repositorio. El `attribute_condition` del provider **solo acepta tokens de este repo en `refs/heads/main`**, así que un PR o un fork no consiguen ni el token federado. Por eso CI corre sin credenciales de GCP. *Descarté* aceptar cualquier rama para hacer `plan` en PRs: habría exigido una segunda SA de solo lectura, y para este alcance no vale el riesgo extra.

2. **El valor de la API_KEY nunca toca el repo ni el estado de Terraform.** Se genera con un recurso `ephemeral "random_password"` y se escribe en Secret Manager con `secret_data_wo`, un argumento *write-only* de Terraform ≥ 1.11. Cloud Run lo monta como variable de entorno desde Secret Manager. Para rotarlo hay que subir `api_key_version`. *Descarté* tres alternativas:
   - `random_password` normal: el valor queda en texto plano en el estado.
   - Cargarlo a mano con `gcloud secrets versions add`: no es reproducible y obliga a usar `-target` en el primer apply.
   - Leerlo con el SDK de Secret Manager desde la app: suma dependencias y latencia en el arranque sin ganar seguridad.

3. **Terraform maneja la configuración y el pipeline maneja la imagen.** `lifecycle.ignore_changes` sobre la imagen del contenedor evita que un `terraform apply` revierta lo que desplegó el pipeline. El pipeline usa `gcloud run deploy --image` y hereda el resto de la configuración (SA, secretos, límites). *Descarté* dos alternativas:
   - Que el pipeline corra `terraform apply` con la nueva imagen: su SA necesitaría permisos de admin sobre IAM, WIF y presupuesto, lo que rompe el mínimo privilegio.
   - Que el pipeline cree el servicio entero con gcloud: la configuración saldría de IaC.

4. **Cloud Run con `min=0` y `max=3`, `cpu_idle` y 256 MiB.** La app es stateless y el tráfico se concentra en horario laboral, así que fuera de horario el costo es ~0. `max_instances` frena el gasto ante abuso. *Descarté* GKE (sobredimensionado y con costo fijo) y `min=1` (~USD 10/mes por sí solo). En un servicio real evaluaría `min=1` solo en horario laboral.

5. **Bootstrap del bucket de estado en un stack aparte, con estado local.** Así se resuelve el problema del huevo y la gallina, y todo sigue siendo `terraform destroy`-able. *Descarté* crearlo con `gcloud` (queda fuera de IaC) y migrar el estado del stack principal (es un paso manual frágil).

6. **Go con solo la librería estándar y una imagen distroless.** La imagen pesa ~10 MB, no tiene shell ni dependencias de terceros que parchear, y arranca rápido, lo que acorta el cold start. *Descarté* Python, que da una imagen más grande y arranques más lentos para el mismo resultado.

7. **Trivy bloquea solo CRITICAL/HIGH con parche disponible (`--ignore-unfixed`).** Un gate que falla por vulnerabilidades sin solución detiene los despliegues sin dar nada que hacer, y el equipo termina desactivándolo. El reporte completo sigue visible en *Security*. *Descarté* Snyk: requiere cuenta y token, y se solapa con Trivy + Dependabot. También descarté bloquear por cualquier severidad, porque una regla LOW nueva rompería CI sin aportar seguridad real.

## Problemas encontrados al montarlo

- **`cloudresourcemanager` deshabilitada:** el stack principal lee el proyecto (`data.google_project`) antes de poder habilitar APIs. Se movió al bootstrap.
- **Diff perpetuo en el presupuesto:** un `all_updates_rule` con valores por defecto vuelve vacío de la API, y Terraform proponía cambiarlo en cada `plan`. Eso habría sido falso drift. Ahora el bloque solo se declara si hay correo adicional.
- **Error interno de Cloud Run en el primer `apply`:** pasó con la API recién habilitada en un proyecto nuevo. Terraform marcó el servicio como *tainted* y un segundo `apply` lo recreó sin cambios de código.
- **CI:** gitleaks-action necesita `pull-requests: read` para listar los commits del PR. hadolint (DL3066) pidió un UID numérico (`USER 65532:65532`), que además es lo que exige `runAsNonRoot`.

## Pendiente (lo que haría después)

- **Pipeline de infraestructura:** `terraform plan` comentado en el PR y `apply` al fusionar, con una SA de Terraform separada. Hoy Terraform se aplica desde la máquina del operador.
- **Detección de drift (Parte B, opción 3):** `terraform plan -detailed-exitcode` programado.
- **Supply chain:** SBOM firmado y Binary Authorization (opción 2), para que solo corran en Cloud Run imágenes atestadas por el pipeline.
- **Exposición:** Load Balancer con Cloud Armor (WAF y rate limiting) y dominio propio. La `X-API-Key` de esta prueba es un control de demo, no autenticación de ciudadanos.
- **Observabilidad:** SLO de disponibilidad y latencia, uptime check y alerta de error budget.
- **Endurecer WIF:** condicionar por `repository_id` y `repository_owner_id`, que son inmutables, en lugar del nombre del repo.
- **Despliegue progresivo:** `--no-traffic` más canary con `update-traffic` y rollback automático si falla el smoke test.

## Uso de IA

Usé **Claude Code (Claude Opus 5.5)** como asistente para generar código, Terraform, workflows y documentación. Revisé, ajusté y validé todo (`terraform validate`, CI). Los commits generados con el asistente conservan la línea `Co-Authored-By: Claude`, como pide la regla 6.
