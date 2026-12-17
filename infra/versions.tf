terraform {
  # >= 1.11 por los argumentos write-only (secret_data_wo) y recursos efímeros.
  required_version = ">= 1.11"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 8.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.7"
    }
  }

  # Configuración parcial: el bucket se pasa en `terraform init`
  #   terraform init -backend-config="bucket=<project_id>-tfstate"
  backend "gcs" {
    prefix = "plataforma-tramites"
  }
}

provider "google" {
  project = var.project_id
  region  = var.region

  # La API de presupuestos (billingbudgets) exige proyecto de cuota cuando se
  # usan credenciales de usuario (ADC).
  user_project_override = true
  billing_project       = var.project_id

  default_labels = {
    app        = "tramites"
    managed-by = "terraform"
  }
}
