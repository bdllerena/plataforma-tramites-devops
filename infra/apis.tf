locals {
  apis = [
    "artifactregistry.googleapis.com",
    "run.googleapis.com",
    "secretmanager.googleapis.com",
    "iam.googleapis.com",
    "iamcredentials.googleapis.com", # WIF: impersonación de la SA del pipeline
    "sts.googleapis.com",            # WIF: intercambio de token OIDC
    "billingbudgets.googleapis.com",
    "cloudresourcemanager.googleapis.com",
  ]
}

resource "google_project_service" "apis" {
  for_each = toset(local.apis)

  service = each.value
  # No se deshabilitan en destroy: otras cargas del proyecto podrían usarlas
  # y deshabilitarlas no tiene costo.
  disable_on_destroy = false
}

data "google_project" "this" {}
