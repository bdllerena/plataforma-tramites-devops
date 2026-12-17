# Bootstrap: crea el bucket GCS que guarda el estado remoto del stack principal.
# Es el único stack con estado local (problema huevo-gallina). Se aplica una vez
# y se destruye al final, después de `terraform destroy` en infra/.

terraform {
  required_version = ">= 1.11"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 8.0"
    }
  }
}

variable "project_id" {
  type        = string
  description = "ID del proyecto GCP."
}

variable "region" {
  type    = string
  default = "us-central1"
}

provider "google" {
  project = var.project_id
  region  = var.region
}


# APIs que Terraform necesita para operar el stack principal (lectura del
# proyecto). Se habilitan aquí porque el stack principal no puede habilitarlas
# antes de usarlas.
resource "google_project_service" "bootstrap" {
  for_each = toset(["cloudresourcemanager.googleapis.com", "serviceusage.googleapis.com"])

  service            = each.value
  disable_on_destroy = false
}

resource "google_storage_bucket" "tfstate" {
  name     = "${var.project_id}-tfstate"
  location = var.region

  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  # Permite `terraform destroy` aunque haya versiones de estado guardadas.
  force_destroy = true

  versioning {
    enabled = true
  }

  # Mantiene solo las últimas 10 versiones no actuales del estado.
  lifecycle_rule {
    condition {
      num_newer_versions = 10
      with_state         = "ARCHIVED"
    }
    action {
      type = "Delete"
    }
  }

  labels = {
    app        = "tramites"
    managed-by = "terraform"
  }
}

output "state_bucket" {
  value = google_storage_bucket.tfstate.name
}
