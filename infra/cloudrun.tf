resource "google_cloud_run_v2_service" "api" {
  name                = var.service_name
  location            = var.region
  ingress             = "INGRESS_TRAFFIC_ALL"
  deletion_protection = false # requisito: todo se destruye con terraform destroy

  template {
    service_account                  = google_service_account.runtime.email
    max_instance_request_concurrency = 80
    timeout                          = "10s"

    scaling {
      # 0 instancias fuera de horario laboral = costo ~0. Para producción
      # real se evaluaría min=1 en horario laboral para eliminar cold starts.
      min_instance_count = 0
      max_instance_count = var.max_instances
    }

    containers {
      image = var.bootstrap_image

      ports {
        container_port = 8080
      }

      resources {
        limits = {
          cpu    = "1"
          memory = "256Mi"
        }
        cpu_idle          = true # CPU se cobra solo mientras atiende requests
        startup_cpu_boost = true
      }

      # Secret Manager -> variable de entorno. La app nunca ve la llave en el repo.
      env {
        name = "API_KEY"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.api_key.secret_id
            version = "latest"
          }
        }
      }

      startup_probe {
        http_get {
          path = "/health"
        }
        period_seconds    = 3
        failure_threshold = 10
      }

      liveness_probe {
        http_get {
          path = "/health"
        }
        period_seconds = 30
      }
    }
  }

  # Terraform es dueño de la CONFIGURACIÓN; el pipeline es dueño de la IMAGEN.
  # Sin esto, cada `apply` revertiría la versión desplegada por el pipeline.
  lifecycle {
    ignore_changes = [
      template[0].containers[0].image,
      client,
      client_version,
    ]
  }

  depends_on = [
    google_secret_manager_secret_version.api_key,
    google_secret_manager_secret_iam_member.runtime_api_key,
  ]
}

# Servicio público: lo consultan ciudadanos. La API_KEY protege el endpoint
# de datos; /health queda abierto para probes y monitoreo.
resource "google_cloud_run_v2_service_iam_member" "public" {
  name     = google_cloud_run_v2_service.api.name
  location = google_cloud_run_v2_service.api.location
  role     = "roles/run.invoker"
  member   = "allUsers"
}
