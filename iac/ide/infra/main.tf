/**
 * Main resources for Langflow IDE deployment.
 *
 * Copyright 2024 Translucent Computing Inc.
*/

locals {
  namespace = data.terraform_remote_state.gke_man_after.outputs.kubert_langflow_namespace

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

}

# Deploy LangFlow IDE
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
  set {
    name = "backend.metrics.podMonitor.labels.${data.terraform_remote_state.prom_stack.outputs.prometheus_selector_key}"
    value = data.terraform_remote_state.prom_stack.outputs.prometheus_selector_value
  }

  set {
    name = "fullnameOverride"
    value = var.fullnameOverride
  }
}
