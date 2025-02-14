/**
 * Variables for postgresql deployment.
 *
 * Copyright 2024 Translucent Computing Inc.
 */

variable "impersonate_account" {
  type        = string
  description = "The service account that TF used for Google provider."
}

variable "environment" {
  description = "The deployment environment."
  type        = string
}

variable "project_id" {
  description = "Project ID."
  type        = string
}

variable "cluster_name" {
  description = "Cluster name."
  type        = string
}

variable "cluster_location" {
  description = "Cluster zone or region."
  type        = string
}

variable "data_gke_man_bucket" {
  description = "TF state GCS bucket for GKE management"
  type        = string
}

variable "data_gke_man_bucket_prefix" {
  description = "Folder for the GCS bucket for GKE management"
  type        = string
}

variable "data_gke_man_after_bucket" {
  description = "TF state GCS bucket for GKE management after Vault deployment."
  type        = string
}

variable "data_gke_man_after_bucket_prefix" {
  description = "Folder for the GCS bucket for GKE management after Vault deployment."
  type        = string
}

variable "data_vault_bucket" {
  description = "TF state GCS bucket for Vault deployment."
  type        = string
}

variable "data_vault_bucket_prefix" {
  description = "Folder for the GCS bucket for Vault deployment."
  type        = string
}

variable "data_vault_config_bucket" {
  description = "TF state GCS bucket for Vault configuration."
  type        = string
}

variable "data_vault_config_bucket_prefix" {
  description = "Folder for the GCS bucket for Vault configuration."
  type        = string
}

variable "data_external_secret_management_bucket" {
  description = "TF state GCS bucket for External Secret management."
  type        = string
}

variable "data_external_secret_management_bucket_prefix" {
  description = "Folder for the GCS bucket for External Secret management."
  type        = string
}

variable "chart_version" {
  description = "Helm chart version to deploy."
  type        = string
}

variable "chart_release_name" {
  type        = string
  description = "Helm chart release name"
}

variable "primary_resources" {
  type = object({
    requests = object({
      cpu    = string
      memory = string
    })
    limits = object({
      cpu    = string
      memory = string
    })
  })
  description = "Compute Resources required by the container. CPU/RAM requests/limits"
}

variable "primary_storage_size" {
  description = "Size of the disk for the primary database."
  type        = string
}

variable "tls_config" {
  type = object({
    tls_key = string
    tls_crt = string
    tls_ca  = string
  })
  description = "TLS file names in the TLS secret."
}

variable "audit_config" {
  type = object({
    logHostname       = bool
    logConnections    = bool
    logDisconnections = bool
    clientMinMessages = string
    logTimezone       = string
  })
  description = "Audit logs configuration."
}

variable "auth_config" {
  type = object({
    postgresPassword = string
    username = string
    password = string
    database = string
  })
  description = "Initial database configuration."
}

variable "database_port" {
  description = "PostgreSQL port to access the database."
  type        = number
}

variable "database_metrics_user_username" {
  description = "PostgreSQl username for user that access metrics."
  type        = string
}
variable "database_metrics_user_password" {
  description = "PostgreSQl temp password for user that access metrics."
  type        = string
}
