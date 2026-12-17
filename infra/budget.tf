resource "google_monitoring_notification_channel" "budget_email" {
  count        = var.budget_alert_email == "" ? 0 : 1
  display_name = "Alertas de presupuesto"
  type         = "email"
  labels = {
    email_address = var.budget_alert_email
  }
}

resource "google_billing_budget" "project" {
  billing_account = var.billing_account_id
  display_name    = "tramites-${var.project_id}-${var.budget_amount}${var.budget_currency}"

  budget_filter {
    projects = ["projects/${data.google_project.this.number}"]
  }

  amount {
    specified_amount {
      currency_code = var.budget_currency
      units         = tostring(var.budget_amount)
    }
  }

  # Avisos al 50 %, 90 % y 100 % del gasto real, y al 100 % del pronóstico
  # (aviso temprano si la tendencia del mes va a superar el tope).
  threshold_rules {
    threshold_percent = 0.5
  }
  threshold_rules {
    threshold_percent = 0.9
  }
  threshold_rules {
    threshold_percent = 1.0
  }
  threshold_rules {
    threshold_percent = 1.0
    spend_basis       = "FORECASTED_SPEND"
  }

  all_updates_rule {
    # Notifica a los administradores de facturación + correo opcional.
    disable_default_iam_recipients   = false
    monitoring_notification_channels = google_monitoring_notification_channel.budget_email[*].id
  }

  depends_on = [google_project_service.apis]
}
