/**
 * Main resources for Langflow IDE deployment.
 *
 * Copyright 2024 Translucent Computing Inc.
*/

# Define local variables for configuration and template string
locals {
  # Get namespace from remote state of GKE deployment
  namespace = data.terraform_remote_state.gke_man_after.outputs.kubert_langflow_namespace

  # Ingress configuration in YAML format for the Helm chart
  # This configures the Kubernetes Ingress resource with TLS and hostname
  ingress = <<EOF
ingress:
  enabled: true
  ingressClassName: ${data.terraform_remote_state.ingress.outputs.ingress_class_name}
  pathType: ImplementationSpecific
  hostname: ${var.langflow_ide_domain}
  path: /
  tls: true  
  defaultAnnotations:
    enabled: true
    clusterIssuer: ${data.terraform_remote_state.certs.outputs.letsencrypt_cluster_issuer_prod}
    corsAllowedOrigins: []
    corsAllowedHeaders: []
    frameAncestors: [] 
 EOF

  # External PostgreSQL database configuration
  # Connects Langflow to an externally managed database with TLS enabled
  external_database = <<EOF
backend:
  externalDatabase:
    enabled: true
    type: "postgresql"
    secretName: "${data.terraform_remote_state.es_man.outputs.langflow_database_secret_name}"
    secretHostKey: "${data.terraform_remote_state.es_man.outputs.langflow_database_secret_keys.host_key}"
    secretPortKey: "${data.terraform_remote_state.es_man.outputs.langflow_database_secret_keys.port_key}"
    secretUserKey: "${data.terraform_remote_state.es_man.outputs.langflow_database_secret_keys.user_key}"
    secretDatabaseKey: "${data.terraform_remote_state.es_man.outputs.langflow_database_secret_keys.database_key}"
    secretPasswordKey: "${data.terraform_remote_state.es_man.outputs.langflow_database_secret_keys.password_key}"
    tlsEnabled: true
    tlsSecretName: "${data.terraform_remote_state.es_man.outputs.database_langflow_tls_secret_name}"
    tlsSecretNameCAKey: "ca.crt" #TODO: update to pull from security TF state   
EOF

  # Define names used for the Kubernetes secret
  secret_name = "langflow-backend"

}

# Generate a secure random string for Langflow secret key
# This creates a random password that will be used as the application's secret key
resource "random_password" "langflow_secret_key" {
  length           = 43        # Produces ~32 bytes of randomness when base64 encoded
  special          = true
  override_special = "-_"      # Only use URL-safe special characters
  min_lower        = 1
  min_upper        = 1
  min_numeric      = 1
  min_special      = 1
}

# Create a Kubernetes secret for the Langflow backend
resource "kubernetes_secret" "langflow_secret" {
  metadata {
    name      = "${local.secret_name}"
    namespace = local.namespace
  }

  data = {
    "LANGFLOW_SECRET_KEY" = random_password.langflow_secret_key.result
  }
}


# Deploy LangFlow IDE using Helm
# This creates a Helm release for the Langflow application
resource "helm_release" "langflow_ide" {
  repository = "oci://northamerica-northeast2-docker.pkg.dev/tcinc-dev/tc-tekstack-kps-na-ne2-helm"
  chart      = "langflow-ide"
  name       = var.chart_release_name
  version    = var.chart_version
  namespace  = local.namespace

  values = [
    "${file("values.yaml")}",
    yamlencode({backend={resources=var.resources_backend}}),
    yamlencode({frontend={resources=var.resources_frontend}}),
    local.ingress,
    local.external_database
  ]

  # Add Prometheus labels to the backend pod for monitoring
  # This enables Prometheus to discover and scrape metrics from Langflow
  set {
    name = "backend.metrics.podMonitor.labels.${data.terraform_remote_state.prom_stack.outputs.prometheus_selector_key}"
    value = data.terraform_remote_state.prom_stack.outputs.prometheus_selector_value
  }

  # Override the full name used for Kubernetes resources
  set {
    name = "fullnameOverride"
    value = var.fullnameOverride
  }

  # Backend secret with app variables
  set {
    name = "backend.extraEnvVarsSecret"
    value = local.secret_name
  }
}
