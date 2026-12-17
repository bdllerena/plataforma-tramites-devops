# Dos identidades separadas, cada una con lo mínimo y a nivel de RECURSO
# (no de proyecto) siempre que GCP lo permite.

# --- Runtime: identidad con la que corre el contenedor en Cloud Run ---------
resource "google_service_account" "runtime" {
  account_id   = "tramites-run"
  display_name = "Runtime de tramites-api (Cloud Run)"
  depends_on   = [google_project_service.apis]
}

# Solo puede leer ESTE secreto.
resource "google_secret_manager_secret_iam_member" "runtime_api_key" {
  secret_id = google_secret_manager_secret.api_key.id
  role      = "roles/secretmanager.secretAccessor"
  member    = google_service_account.runtime.member
}

# --- Pipeline: identidad que usa GitHub Actions vía WIF ---------------------
resource "google_service_account" "deployer" {
  account_id   = "github-deployer"
  display_name = "Pipeline de GitHub Actions (WIF, sin llaves)"
  depends_on   = [google_project_service.apis]
}

# Publicar imágenes solo en este repositorio de Artifact Registry.
resource "google_artifact_registry_repository_iam_member" "deployer_writer" {
  location   = google_artifact_registry_repository.images.location
  repository = google_artifact_registry_repository.images.name
  role       = "roles/artifactregistry.writer"
  member     = google_service_account.deployer.member
}

# Desplegar revisiones solo en este servicio de Cloud Run.
resource "google_cloud_run_v2_service_iam_member" "deployer_developer" {
  name     = google_cloud_run_v2_service.api.name
  location = google_cloud_run_v2_service.api.location
  role     = "roles/run.developer"
  member   = google_service_account.deployer.member
}

# Cloud Run exige "actAs" sobre la SA de runtime para desplegar con ella.
# Se otorga sobre ESA SA, no a nivel de proyecto.
resource "google_service_account_iam_member" "deployer_act_as_runtime" {
  service_account_id = google_service_account.runtime.name
  role               = "roles/iam.serviceAccountUser"
  member             = google_service_account.deployer.member
}
