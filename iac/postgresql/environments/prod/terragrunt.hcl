# TERRAGRUNT CONFIGURATION
#
# Configuration for the prod environment.
#
# Copyright 2023 Translucent Computing Inc.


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

  # Vault TF state config
  data_vault_bucket        = "tc-tekstack-kps-terraform-state-bucket"
  data_vault_bucket_prefix = "gke/security/vault/${local.environment}"

  # Vault config TF state config
  data_vault_config_bucket        = "tc-tekstack-kps-terraform-state-bucket"
  data_vault_config_bucket_prefix = "gke/security/vault/${local.environment}/config"

  # External Secret management TF state config
  data_external_secret_management_bucket        = "tc-tekstack-kps-terraform-state-bucket"
  data_external_secret_management_bucket_prefix = "gke/security/external_secrets/management//${local.environment}"

  chart_version = "16.4.7"
  chart_release_name = "postgresql-langflow"

  primary_resources = {
    requests = {
      cpu    = "250m"
      memory = "256Mi"
    }
    limits = {
      cpu    = "500m"
      memory = "1024Mi"
    }
  }

  primary_storage_size = "100Gi"

  tls_config = {
    tls_key = "tls.key"
    tls_crt = "tls.crt"
    tls_ca  = "ca.crt"
  }

  audit_config = {
    logHostname       = true
    logConnections    = true
    logDisconnections = true
    clientMinMessages = "log"
    logTimezone       = "America/Toronto"
  }

  auth_config = {
    postgresPassword = "temp_password" # temp root password only used to deploy the database server
    database = "langflow"
    username = "langflow"
    password = "langflow_temp" # temp langflow user password for the langflow database, only used during deployment
  }

  database_port = 5432

  database_metrics_user_username = "kubert_metrics"
  database_metrics_user_password = "kubert_metrics_temp"
}
