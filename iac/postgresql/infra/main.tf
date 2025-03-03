/**
 * Terraform configuration for deploying PostgreSQL in Kubernetes.
 *
 * This setup includes configurations for:
 * - TLS for secure connections.
 * - Initial database and user setup for Langflow, with immediate password rotation for security.
 * - pg_hba.conf for managing connection authentication.
 * - Resource allocations for the PostgreSQL pod.
 * - Integration with reloader for automatic reloads on secret changes.
 *
 * Copyright 2025 Translucent Computing Inc.
 */

locals {
  # Retrieve the langflow namespace from GKE management Terraform state
  namespace = data.terraform_remote_state.gke_man_after.outputs.kubert_langflow_namespace

  # Retrieve the database Langflow service name 
  service_name = data.terraform_remote_state.vault_config.outputs.pki_database_langflow_service_name

  # Custom environment variables for the PostgreSQL Helm chart to set timezone for audit logs.
  extra_env_vars = <<EOF
primary:
  extraEnvVars:
    - name: POSTGRESQL_TIMEZONE
      value: "${var.audit_config.logTimezone}"

EOF

  # Custom pg_hba.conf configuration for PostgreSQL to allow md5 authentication
  primary_pg_hba_configuration = <<EOF
primary:
  pgHbaConfiguration: |-
    hostssl     all             all             0.0.0.0/0               md5
    hostssl     all             all             ::/0                    md5
    local       all             all                                     md5
EOF

  # Templatefile for initializing the Langflow database, user, and metrics user
  initdb_script = templatefile("${path.module}/scripts/init.tftpl", {
    auth_config_postgresPassword = var.auth_config.postgresPassword
    auth_config_username = var.auth_config.username
    auth_config_password = var.auth_config.password
    auth_config_database = var.auth_config.database
    metrics_username = var.database_metrics_user_username
    metrics_password = var.database_metrics_user_password
  })

  # Helm chart value to inject initdb script for database initialization
  initdb = <<EOF
primary:
  initdb:
    scripts:
      create_langflow_database.sh: |
${indent(8, local.initdb_script)}
EOF

  # Reloader annotation to trigger pod restarts on secret changes related to TLS
  reloader = <<EOF
primary:
  annotations:
    secret.reloader.stakater.com/reload: "${data.terraform_remote_state.es_man.outputs.database_langflow_tls_secret_name}"
EOF
}

# Generate filename
resource "random_id" "filename_suffix" {
  byte_length = 4
}

# Network policy fix to be used with Helm post renderer
resource "local_file" "network_policy_renderer" {
  filename = "${path.root}/network_policy_renderer${random_id.filename_suffix.hex}.sh"
  content = <<-EOT
  #!/bin/bash

  # clean up tmp files
  rm -f /tmp/manifest.yaml
  rm -f /tmp/network-policy.yaml

  # Read stdin helm render manifest
  cat <&0 > /tmp/manifest.yaml

  # Create new network policy
  cat <<EOF > /tmp/network-policy.yaml
  ---
  kind: NetworkPolicy
  apiVersion: networking.k8s.io/v1
  metadata:
    name: ${ local.service_name }
    namespace: ${ local.namespace }
    labels:
      app.kubernetes.io/component: primary
      app.kubernetes.io/instance: postgresql-langflow      
      app.kubernetes.io/name: postgresql            
      app.kubernetes.io/component: primary
  spec:
    podSelector:
      matchLabels: 
        app.kubernetes.io/component: primary
        app.kubernetes.io/instance: postgresql-langflow
        app.kubernetes.io/name: postgresql        
    policyTypes:
      - Ingress
      - Egress
    egress:
      # Allow dns resolution
      - ports:
          - port: 53
            protocol: UDP
          - port: 53
            protocol: TCP
      # Allow access to Linkerd
      - to:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: kubert-security
          podSelector:
            matchExpressions:
            - key: linkerd.io/control-plane-component
              operator: Exists      
    ingress:
      - from:
          - podSelector:
              matchLabels:
                ${ local.service_name }-client: "true"
      - from:      
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: kubert-security
          podSelector:
            matchLabels:
              app.kubernetes.io/instance: vault
              app.kubernetes.io/name: vault
              vault-active: "true"
  EOF

  # Combine the manifests
  cat /tmp/manifest.yaml /tmp/network-policy.yaml
  EOT
}


# Deploy Langflow PostgreSQL using the Helm chart with custom configurations.
resource "helm_release" "postgresql_langflow" {
  repository       = "oci://registry-1.docker.io/bitnamicharts"
  chart            = "postgresql"

  name             = var.chart_release_name
  version          = var.chart_version
  namespace        = local.namespace
  timeout          = 600
  
  depends_on = [ local_file.network_policy_renderer ]

  postrender {
    binary_path = local_file.network_policy_renderer.filename
  }

  # Compilation of values for the Helm chart, including custom configurations and resource allocations
  values = [
    "${file("values.yaml")}", # Base values from values.yaml
    local.extra_env_vars, # Custom environment variables
    local.initdb, # initdb script for database initialization
    local.primary_pg_hba_configuration, # Custom pg_hba configuration
    yamlencode({primary={resources=var.primary_resources}}), # Resource requests and limits for primary pod
    local.reloader # Reloader annotation for secret updates
  ]

  set {
    name  = "networkPolicyRendererContentHash" # A dummy setting name
    value = sha256(file(local_file.network_policy_renderer.filename)) # Hash the file content
  }

  # Additional configurations set directly, including service name and TLS setup.

  set {
    name  = "fullnameOverride"
    value = local.service_name
  }

  set {
    name  = "service.ports.postgresql"
    value = var.database_port
  }

  # Storage config
  set {
    name  = "primary.persistence.storageClass"
    value = data.terraform_remote_state.gke_man.outputs.storageclass_standard_retain_wait # Storage class from GKE management
  }
  set {
    name  = "primary.persistence.size"
    value = var.primary_storage_size
  }

  # TLS config - Fetch TLS secret name from external secrets management state
  set {
    name  = "tls.certificatesSecret"
    value = data.terraform_remote_state.es_man.outputs.database_langflow_tls_secret_name
  }
  set {
    name  = "tls.certFilename"
    value = var.tls_config.tls_crt
  }
  set {
    name  = "tls.certKeyFilename"
    value = var.tls_config.tls_key
  }
  set {
    name  = "tls.certCAFilename"
    value = var.tls_config.tls_ca
  }

  # Audit config - Configure audit logging parameters from variables
  set {
    name  = "audit.logHostname"
    value = var.audit_config.logHostname
  }
  set {
    name  = "audit.logConnections"
    value =  var.audit_config.logConnections
  }
  set {
    name  = "audit.logDisconnections"
    value =  var.audit_config.logDisconnections
  }
  set {
    name  = "audit.clientMinMessages"
    value =  var.audit_config.clientMinMessages
  }
  set {
    name  = "audit.logTimezone"
    value =  var.audit_config.logTimezone
  }

  # Auth config - Configure initial admin password from variable
  set {
    name  = "auth.postgresPassword"
    value = var.auth_config.postgresPassword
  }
}
