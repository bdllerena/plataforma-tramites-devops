output "service_url" {
  value = google_cloud_run_v2_service.api.uri
}

output "artifact_registry_repo" {
  description = "Ruta base de las imágenes (GitHub variable GAR_REPO)."
  value       = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.images.repository_id}"
}

output "wif_provider" {
  description = "GitHub variable WIF_PROVIDER."
  value       = google_iam_workload_identity_pool_provider.github.name
}

output "deployer_service_account" {
  description = "GitHub variable DEPLOYER_SA."
  value       = google_service_account.deployer.email
}

output "runtime_service_account" {
  value = google_service_account.runtime.email
}

output "api_key_secret" {
  description = "Leer con: gcloud secrets versions access latest --secret=<valor>"
  value       = google_secret_manager_secret.api_key.secret_id
}
