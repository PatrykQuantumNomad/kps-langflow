<!-- BEGINNING OF PRE-COMMIT-TERRAFORM DOCS HOOK -->
## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| chart\_release\_name | Helm chart release name | `string` | n/a | yes |
| chart\_version | Helm chart version to deploy. | `string` | n/a | yes |
| cluster\_location | Cluster zone or region. | `string` | n/a | yes |
| cluster\_name | Cluster name. | `string` | n/a | yes |
| data\_certs\_bucket | The GCS bucket where the Certs configuration is stored. | `string` | n/a | yes |
| data\_certs\_bucket\_prefix | The GCS bucket prefix where the Certs configuration is stored. | `string` | n/a | yes |
| data\_cloud\_build\_bucket | TF state GCS bucket for Cloud Build | `string` | n/a | yes |
| data\_cloud\_build\_bucket\_prefix | Folder for the GCS bucket for Cloud Build | `string` | n/a | yes |
| data\_es\_man\_bucket | TF state GCS bucket for external secrets management | `string` | n/a | yes |
| data\_es\_man\_bucket\_prefix | Folder for the GCS bucket for external secrets management | `string` | n/a | yes |
| data\_gke\_man\_after\_bucket | TF state GCS bucket for GKE management after Vault deployment. | `string` | n/a | yes |
| data\_gke\_man\_after\_bucket\_prefix | Folder for the GCS bucket for GKE management after Vault deployment. | `string` | n/a | yes |
| data\_gke\_man\_bucket | TF state GCS bucket for GKE management | `string` | n/a | yes |
| data\_gke\_man\_bucket\_prefix | Folder for the GCS bucket for GKE management | `string` | n/a | yes |
| data\_ingress\_bucket | The GCS bucket where the Ingress configuration is stored. | `string` | n/a | yes |
| data\_ingress\_bucket\_prefix | The GCS bucket prefix where the Ingress configuration is stored. | `string` | n/a | yes |
| data\_kc\_bucket | TF state GCS bucket for Keycloak | `string` | n/a | yes |
| data\_kc\_bucket\_prefix | Folder for the GCS bucket for Keycloak | `string` | n/a | yes |
| data\_kc\_man\_bucket | TF state GCS bucket for Keycloak management | `string` | n/a | yes |
| data\_kc\_man\_bucket\_prefix | Folder for the GCS bucket for Keycloak management | `string` | n/a | yes |
| data\_prom\_stack\_bucket | TF state GCS bucket for Prometheus deployment. | `string` | n/a | yes |
| data\_prom\_stack\_bucket\_prefix | Folder for the GCS bucket for Prometheus deployment. | `string` | n/a | yes |
| environment | The deployment environment. | `string` | n/a | yes |
| fullnameOverride | Override the default fullname of the chart. | `string` | n/a | yes |
| impersonate\_account | The service account that TF used for Google provider. | `string` | n/a | yes |
| langflow\_ide\_domain | Langflow IDE domain used by Ingress | `string` | n/a | yes |
| project\_id | Project ID. | `string` | n/a | yes |
| region | Project default region. | `string` | n/a | yes |
| resources\_backend | Container resources for the Langflow backend. | <pre>object({<br>    requests = object({<br>      cpu    = string<br>      memory = string<br>    })<br>    limits = object({<br>      cpu    = string<br>      memory = string<br>    })<br>  })</pre> | n/a | yes |
| resources\_frontend | Container resources for the Langflow frontend. | <pre>object({<br>    requests = object({<br>      cpu    = string<br>      memory = string<br>    })<br>    limits = object({<br>      cpu    = string<br>      memory = string<br>    })<br>  })</pre> | n/a | yes |

## Outputs

No outputs.

<!-- END OF PRE-COMMIT-TERRAFORM DOCS HOOK -->