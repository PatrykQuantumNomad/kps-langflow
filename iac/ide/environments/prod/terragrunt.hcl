# TERRAGRUNT CONFIGURATION
#
# Configuration for the prod environment.
#
# Copyright 2024 Translucent Computing Inc.


# Include configurations that are common used across multiple environments.
include "root" {
  path = find_in_parent_folders()
}

# Include the infra
terraform {
  source = "${get_terragrunt_dir()}/../../infra"
}

locals {
  # Automatically load environment-level variables
  environment_vars = read_terragrunt_config(find_in_parent_folders("env.hcl"))

  # Unpack variables for easy access
  project_id       = local.environment_vars.locals.project_id
  region           = local.environment_vars.locals.region
  short_region     = local.environment_vars.locals.short_region
  zone1            = local.environment_vars.locals.zone1
  service_account  = local.environment_vars.locals.service_account

  # This will get the directory name
  environment = basename(path_relative_to_include())
}

# Inputs for infra
inputs = {
  environment         = local.environment
  project_id          = local.project_id
  region              = local.region
  short_region        = local.short_region
  impersonate_account = local.service_account
  cluster_name        = "tc-tekstack-kps-${local.environment}-cluster"
  cluster_location    = local.zone1

  # TF state for GKE management
  data_gke_man_bucket        = "tc-tekstack-kps-terraform-state-bucket"
  data_gke_man_bucket_prefix = "gke/management/${local.environment}/initial"

  # TF state for GKE management after Vault deployment
  data_gke_man_after_bucket        = "tc-tekstack-kps-terraform-state-bucket"
  data_gke_man_after_bucket_prefix = "gke/management/${local.environment}/after_security"

  # Prometheus TF state config
  data_prom_stack_bucket          = "tc-tekstack-kps-terraform-state-bucket"
  data_prom_stack_bucket_prefix = "gke/observability/prometheus-stack/${local.environment}"

  # TF state for external secrets management
  data_es_man_bucket = "tc-tekstack-kps-terraform-state-bucket"
  data_es_man_bucket_prefix = "gke/security/external_secrets/management/${local.environment}"

  # Ingress TF state config
  data_ingress_bucket        = "tc-tekstack-kps-terraform-state-bucket"
  data_ingress_bucket_prefix = "gke/ingress/nginx_ingress/${local.environment}"

  # Certs TF state config
  data_certs_bucket        = "tc-tekstack-kps-terraform-state-bucket"
  data_certs_bucket_prefix = "gke/ingress/cert-manager/certs/${local.environment}"

  # TF state for Keycloak management
  data_kc_man_bucket = "tc-tekstack-kps-terraform-state-bucket"
  data_kc_man_bucket_prefix = "gke/security/keycloak/management/${local.environment}/config"

  # TF state for Keycloak
  data_kc_bucket = "tc-tekstack-kps-terraform-state-bucket"
  data_kc_bucket_prefix = "gke/security/keycloak/${local.environment}"

  data_cloud_build_bucket = "tc-tekstack-kps-terraform-state-bucket"
  data_cloud_build_bucket_prefix = "cloud_build/${local.environment}"


  chart_version = "0.1.20"
  chart_release_name = "langflow-ide"

  langflow_ide_domain = "agentic.kubert.tekstackapps.com"

  resources_backend = {
    requests = {
      cpu    = "500m"
      memory = "1Gi"
    }
    limits = {
      cpu    = "1"
      memory = "2Gi"
    }
  }

  resources_frontend = {
    requests = {
      cpu    = "300m"
      memory = "512Mi"
    }
    limits = {
      cpu    = "300m"
      memory = "512Mi"
    }
  }

  fullnameOverride = "langflow-ide"
}
