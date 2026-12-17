variable "project_id" {
  type        = string
  description = "ID del proyecto GCP."
}

variable "region" {
  type        = string
  description = "Región para Cloud Run y Artifact Registry."
  default     = "us-central1"
}

variable "service_name" {
  type        = string
  description = "Nombre del servicio Cloud Run."
  default     = "tramites-api"
}

variable "github_repository" {
  type        = string
  description = "Repositorio autorizado a desplegar vía WIF, formato owner/repo."
}

variable "github_deploy_ref" {
  type        = string
  description = "Ref de Git autorizada a obtener credenciales de GCP."
  default     = "refs/heads/main"
}

variable "billing_account_id" {
  type        = string
  description = "ID de la cuenta de facturación (XXXXXX-XXXXXX-XXXXXX) para la alerta de presupuesto."
}

variable "budget_amount" {
  type        = number
  description = "Tope del presupuesto mensual."
  default     = 10
}

variable "budget_currency" {
  type        = string
  description = "Moneda del presupuesto. Debe coincidir con la de la cuenta de facturación."
  default     = "USD"
}

variable "budget_alert_email" {
  type        = string
  description = "Correo adicional para las alertas de presupuesto (opcional)."
  default     = ""
}

variable "max_instances" {
  type        = number
  description = "Máximo de instancias de Cloud Run. Freno de costo ante picos o abuso."
  default     = 3
}

variable "bootstrap_image" {
  type        = string
  description = <<-EOT
    Imagen inicial del servicio, solo para el primer `apply` (antes de que el
    pipeline publique la primera versión). Fijada por digest, no :latest.
    Después el pipeline es dueño de la imagen (ver lifecycle en cloudrun.tf).
  EOT
  default     = "us-docker.pkg.dev/cloudrun/container/hello@sha256:44bfcbb0d45a7e7354093bf16c66c8c3bc955151b5c7c6f52e1c19f008c4c8f6"
}

variable "api_key_version" {
  type        = number
  description = "Incrementar para rotar la API_KEY (genera un valor nuevo, write-only)."
  default     = 1
}
