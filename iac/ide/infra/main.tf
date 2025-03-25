/**
 * Main resources for Langflow IDE deployment.
 *
 * Copyright 2024 Translucent Computing Inc.
*/

# Define local variables for configuration and template string
locals {
  # Get namespace from remote state of GKE deployment
  namespace = data.terraform_remote_state.gke_man_after.outputs.kubert_langflow_namespace
  observability_namespace = data.terraform_remote_state.gke_man_after.outputs.kubert_observability_namespace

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

  backend_statefulAnnotations = <<EOF
backend:
  statefulAnnotations:
    secret.reloader.stakater.com/reload: "${data.terraform_remote_state.es_man.outputs.langflow_global_variables_secret_name},${data.terraform_remote_state.es_man.outputs.langflow_keycloak_client_secret_name},${data.terraform_remote_state.es_man.outputs.langflow_database_secret_name}"      
EOF

  backend_secret_env_vars = <<EOF
backend:
  extraEnvVarsSecrets:
  - ${data.terraform_remote_state.es_man.outputs.langflow_keycloak_client_secret_name}
EOF

  backend_env_vars = <<EOF
backend:
  extraEnvVars: 
  - name: LANGFLOW_AUTO_LOGIN
    value: "False"
  - name: LANGFLOW_NEW_USER_IS_ACTIVE
    value: "False"
  - name: LANGFLOW_KEYCLOAK_ENABLED
    value: "true"
  - name: LANGFLOW_KEYCLOAK_SERVER_URL
    value: https://${data.terraform_remote_state.kc.outputs.keycloak_domain}
  - name: LANGFLOW_KEYCLOAK_REALM
    value: ${data.terraform_remote_state.kc_man.outputs.keycloak_ops_realm} 
  - name: LANGFLOW_KEYCLOAK_CLIENT_ID
    value: $(client-id)
  - name: LANGFLOW_KEYCLOAK_CLIENT_SECRET
    value: $(client-secret)
  - name: LANGFLOW_KEYCLOAK_REDIRECT_URI
    value: "https://${var.langflow_ide_domain}/keycloak/callback"
  - name: LANGFLOW_KEYCLOAK_ADMIN_ROLE
    value: ${data.terraform_remote_state.kc_man.outputs.client_langflow_role_admin}
  - name: LANGFLOW_KEYCLOAK_FORCE_SSO
    value: "true"
  - name: LANGFLOW_ASYNC_FILE
    value: "false"
  - name: LANGFLOW_LOG_ENV
    value: container_json
  - name: LANGFLOW_METRICS_PORT_MODE
    value: separate
EOF

  frontend_user_ids = <<EOF
frontend:
  podSecurityContext:
    runAsUser: ${data.terraform_remote_state.cloud_build.outputs.langflow_frontend_uid}
    runAsGroup: ${data.terraform_remote_state.cloud_build.outputs.langflow_frontend_gid}
    fsGroup: ${data.terraform_remote_state.cloud_build.outputs.langflow_frontend_gid}
  containerSecurityContext:
    runAsUser: ${data.terraform_remote_state.cloud_build.outputs.langflow_frontend_uid}
    runAsGroup: ${data.terraform_remote_state.cloud_build.outputs.langflow_frontend_gid}
EOF

  backend_user_ids = <<EOF
backend:
  podSecurityContext:
    runAsUser: ${data.terraform_remote_state.cloud_build.outputs.langflow_backend_uid}
    runAsGroup: ${data.terraform_remote_state.cloud_build.outputs.langflow_backend_gid}
    fsGroup: ${data.terraform_remote_state.cloud_build.outputs.langflow_backend_gid}
  containerSecurityContext:
    runAsUser: ${data.terraform_remote_state.cloud_build.outputs.langflow_backend_uid}
    runAsGroup: ${data.terraform_remote_state.cloud_build.outputs.langflow_backend_gid}
EOF

  frontend_image = <<EOF
frontend:
  image:
    registry: null
    repository: "${data.terraform_remote_state.cloud_build.outputs.langflow_frontend_image}"    
    tag: "latest"
EOF

  backend_image = <<EOF
backend:
  image:
    registry: null
    repository: "${data.terraform_remote_state.cloud_build.outputs.langflow_backend_image}"    
    tag: "latest"
EOF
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
    local.external_database,
    local.backend_statefulAnnotations,
    local.backend_env_vars,
    local.backend_secret_env_vars,
    local.frontend_user_ids,
    local.backend_user_ids,
    local.frontend_image,
    local.backend_image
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
    value = data.terraform_remote_state.es_man.outputs.langflow_global_variables_secret_name
  }

  # Pod selector for metrics scraping for network policy
  set {
    name = "backend.metrics.podMonitor.podSelector.app\\.kubernetes\\.io/name"
    value = "prometheus"
  }
  set {
    name = "backend.metrics.podMonitor.podSelectorNamespace.kubernetes\\.io/metadata\\.name"
    value = local.observability_namespace
  }
}

resource "terraform_data" "langflow_fastapi_dashboard" {
 input = filemd5("${path.module}/dashboard/fastapi.json")
}

resource "kubernetes_config_map" "langflow_fastapi_dashboard" {
  metadata {
    name      = "langflow-fastapi-dashboard"
    namespace = local.namespace
    labels = {
      "${data.terraform_remote_state.prom_stack.outputs.grafana_dashboard_label_key}" = "${data.terraform_remote_state.prom_stack.outputs.grafana_dashboard_label_value}"
    }
  }
  data = {
    "fastapi-dashboard.json" = file("${path.module}/dashboard/fastapi.json")
  }
  lifecycle {
    replace_triggered_by = [ terraform_data.langflow_fastapi_dashboard ]
  }
}