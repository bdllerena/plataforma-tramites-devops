resource "google_secret_manager_secret" "api_key" {
  secret_id = "tramites-api-key"

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis]
}

# El valor se genera como recurso EFÍMERO y se escribe con un argumento
# write-only: no queda ni en el repositorio ni en el estado de Terraform.
# Para rotar: incrementar var.api_key_version y aplicar.
ephemeral "random_password" "api_key" {
  length  = 40
  special = false
}

resource "google_secret_manager_secret_version" "api_key" {
  secret                 = google_secret_manager_secret.api_key.id
  secret_data_wo         = ephemeral.random_password.api_key.result
  secret_data_wo_version = var.api_key_version
}
