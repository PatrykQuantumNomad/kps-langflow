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
  hosts:
    - host: ${var.langflow_ide_domain}
      paths:
        - path: /
          pathType: ImplementationSpecific
  tls:
    - secretName: langflow-ide-tls
      hosts:
        - ${var.langflow_ide_domain}
  annotations:
    "nginx.ingress.kubernetes.io/proxy-buffer-size": "128k"
    "external-dns.alpha.kubernetes.io/hostname": "${var.langflow_ide_domain}."
    "cert-manager.io/cluster-issuer": ${data.terraform_remote_state.certs.outputs.letsencrypt_cluster_issuer_prod}
    "nginx.ingress.kubernetes.io/limit-rps": "15"
    "nginx.ingress.kubernetes.io/enable-cors": "true"
    "nginx.ingress.kubernetes.io/cors-allow-methods": "*"
    "nginx.ingress.kubernetes.io/cors-allow-origin": "https://${var.langflow_ide_domain}"
    "nginx.ingress.kubernetes.io/cors-allow-credentials": "true"
    "nginx.ingress.kubernetes.io/configuration-snippet": |
        more_clear_headers "Server";
        more_clear_headers "X-Powered-By";
        more_set_headers "X-Frame-Options SAMEORIGIN";
        more_set_headers "X-Xss-Protection: 1; mode=block";
        more_set_headers "X-Content-Type-Options: nosniff";
        more_set_headers "X-Permitted-Cross-Domain-Policies: none";
        more_set_headers "Referrer-Policy: no-referrer";
        more_set_headers "Content-Security-Policy: img-src 'self' data:; font-src 'self' data:; script-src 'unsafe-inline' 'self'; style-src 'unsafe-inline' 'self'; default-src https://${var.langflow_ide_domain}";
        more_set_headers "Permissions-Policy: accelerometer=(),autoplay=(),camera=(),display-capture=(),document-domain=(),encrypted-media=(),fullscreen=(),geolocation=(),gyroscope=(),magnetometer=(),microphone=(),midi=(),payment=(),picture-in-picture=(),publickey-credentials-get=(),screen-wake-lock=(),sync-xhr=(self),usb=(),web-share=(self),xr-spatial-tracking=()";
EOF

  external_database = <<EOF
langflow:
  backend:
    externalDatabase:
      enabled: true
      driver:
        value: "postgresql"
      host:
        valueFrom:
          secretKeyRef:
            key: "${data.terraform_remote_state.es_man.outputs.langflow_database_secret_keys.host_key}"
            name: "${data.terraform_remote_state.es_man.outputs.langflow_database_secret_name}"
      port:
        valueFrom:
          secretKeyRef:
            key: "${data.terraform_remote_state.es_man.outputs.langflow_database_secret_keys.port_key}"
            name: "${data.terraform_remote_state.es_man.outputs.langflow_database_secret_name}"
      user:
        valueFrom:
          secretKeyRef:
            key: "${data.terraform_remote_state.es_man.outputs.langflow_database_secret_keys.user_key}"
            name: "${data.terraform_remote_state.es_man.outputs.langflow_database_secret_name}"
      password:
        valueFrom:
          secretKeyRef:
            key: "${data.terraform_remote_state.es_man.outputs.langflow_database_secret_keys.password_key}"
            name: "${data.terraform_remote_state.es_man.outputs.langflow_database_secret_name}"
      database:
        valueFrom:
          secretKeyRef:
            key: "${data.terraform_remote_state.es_man.outputs.langflow_database_secret_keys.database_key}"
            name: "${data.terraform_remote_state.es_man.outputs.langflow_database_secret_name}"
EOF

}

# Deploy LangFlow IDE
resource "helm_release" "langflow_ide" {
  repository = "https://langflow-ai.github.io/langflow-helm-charts"
  chart      = "langflow-ide"
  name       = var.chart_release_name
  version    = var.chart_version
  namespace  = local.namespace

  values = [
    "${file("values.yaml")}",
    yamlencode({langflow={backend={resources=var.resources_backend}}}),
    yamlencode({langflow={frontend={resources=var.resources_frontend}}}),
    local.ingress,
    local.external_database
  ]
   
  postrender = {
    binary_path = "./patch-ingress.sh"
    args = ["${data.terraform_remote_state.ingress.outputs.ingress_class_name}"]
  }
}
