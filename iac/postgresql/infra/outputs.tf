/**
 * Outputs for postgresql deployment.
 *
 * Copyright 2024 Translucent Computing Inc.
 */

output "temp_password" {
  description = "Temporary root password for postgresql."
  value       = var.auth_config.postgresPassword
}

output "database_name" {
  description = "Name of the Langflow database."
  value       = var.auth_config.database
}

output "database_username" {
  description = "Name of the Langflow user in the Langflow database."
  value       = var.auth_config.username
}

output "database_port" {
  description = "Database port number."
  value       = var.database_port
}

output "database_username_metrics" {
  description = "Username of the Metrics user."
  value = var.database_metrics_user_username
}
