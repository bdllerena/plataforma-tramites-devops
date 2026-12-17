resource "google_artifact_registry_repository" "images" {
  repository_id = "tramites"
  location      = var.region
  format        = "DOCKER"
  description   = "Imágenes de la API de consulta de trámites"

  docker_config {
    # Un tag publicado no se puede sobrescribir: una versión = un contenido.
    immutable_tags = true
  }

  # Control de costo de almacenamiento: conservar las 10 imágenes más recientes.
  cleanup_policy_dry_run = false
  cleanup_policies {
    id     = "conservar-10-recientes"
    action = "KEEP"
    most_recent_versions {
      keep_count = 10
    }
  }
  cleanup_policies {
    id     = "borrar-antiguas"
    action = "DELETE"
    condition {
      older_than = "2592000s" # 30 días
    }
  }

  depends_on = [google_project_service.apis]
}
