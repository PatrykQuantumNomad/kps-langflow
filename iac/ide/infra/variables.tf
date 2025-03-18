/**
 * Variables for Events Exporter deployment.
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

variable "region" {
  description = "Project default region."
  type        = string
}


# Data Sources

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

variable "data_prom_stack_bucket" {
  description = "TF state GCS bucket for Prometheus deployment."
  type        = string
}

variable "data_prom_stack_bucket_prefix" {
  description = "Folder for the GCS bucket for Prometheus deployment."
  type        = string
}

variable "data_es_man_bucket" {
  description = "TF state GCS bucket for external secrets management"
  type        = string
}

variable "data_es_man_bucket_prefix" {
  description = "Folder for the GCS bucket for external secrets management"
  type        = string
}

variable "data_ingress_bucket" {
  description = "The GCS bucket where the Ingress configuration is stored."
  type        = string
}

variable "data_ingress_bucket_prefix" {
  description = "The GCS bucket prefix where the Ingress configuration is stored."
  type        = string
}

variable "data_certs_bucket" {
  description = "The GCS bucket where the Certs configuration is stored."
  type        = string
}

variable "data_certs_bucket_prefix" {
  description = "The GCS bucket prefix where the Certs configuration is stored."
  type        = string
}

variable "data_kc_man_bucket" {
  description = "TF state GCS bucket for Keycloak management"
  type        = string
}

variable "data_kc_man_bucket_prefix" {
  description = "Folder for the GCS bucket for Keycloak management"
  type        = string
}

variable "data_kc_bucket" {
  description = "TF state GCS bucket for Keycloak"
  type        = string
}

variable "data_kc_bucket_prefix" {
  description = "Folder for the GCS bucket for Keycloak"
  type        = string
}

variable "data_cloud_build_bucket" {
  description = "TF state GCS bucket for Cloud Build"
  type        = string
}

variable "data_cloud_build_bucket_prefix" {
  description = "Folder for the GCS bucket for Cloud Build"
  type        = string
}

# Helm chart

variable "chart_version" {
  description = "Helm chart version to deploy."
  type        = string
}

variable "chart_release_name" {
  type        = string
  description = "Helm chart release name"
}

variable "langflow_ide_domain" {
  type        = string
  description = "Langflow IDE domain used by Ingress"
}

variable "resources_backend" {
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
  description = "Container resources for the Langflow backend."
}

variable "resources_frontend" {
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
  description = "Container resources for the Langflow frontend."
}

variable "fullnameOverride" {
  description = "Override the default fullname of the chart."
  type        = string
}