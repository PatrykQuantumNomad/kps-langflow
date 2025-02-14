# Langflow PostgreSQL Deployment Module

This module deploys a PostgreSQL database in a Kubernetes cluster specifically configured for use with Langflow, an agentic AI tool.

This deployment is designed to be secure and production-ready, featuring:

*   **TLS Encryption:** Secure connections are enforced using TLS certificates managed by Vault PKI and provisioned via External Secrets Operator (ESO).
*   **Vault Secret Management:**  Database credentials, including the temporary initial root password, are managed and can be rotated using HashiCorp Vault.
*   **Audit Logging:** PostgreSQL is configured with audit logging to enhance security and compliance.
*   **Resource Management:**  Compute resources (CPU/RAM) and persistent storage are configurable to match workload requirements.
*   **Automatic Secret Reloads:**  Integration with Reloader ensures that PostgreSQL pods automatically reload their configuration when TLS certificates or database secrets are updated in Kubernetes.

## Prerequisites

Before deploying this module, ensure you have the following prerequisites in place:

*   **GKE Cluster:** A Google Kubernetes Engine (GKE) cluster is required to deploy PostgreSQL.
*   **Vault Deployment:** A HashiCorp Vault instance must be deployed and configured within your Kubernetes cluster to manage secrets and PKI. The Vault setup should include:
    *   Root and Intermediate PKI configured for database certificates.
    *   Database Secrets Engine enabled.
    *   Kubernetes Authentication method enabled in Vault.
*   **External Secrets Operator (ESO):** ESO must be installed in your cluster to provision secrets from Vault.
*   **Prometheus Stack (Optional):** If metrics are enabled, a Prometheus and Grafana stack should be deployed in your cluster to collect and visualize PostgreSQL metrics.
*   **Terraform and Terragrunt:** Ensure you have Terraform and Terragrunt installed and configured to manage your infrastructure.
*   **GCP Credentials:**  Your Terraform environment needs to be authenticated with Google Cloud Platform (GCP) and have the necessary permissions to manage GKE, KMS, and other GCP resources.

## Configuration

To deploy the Langflow PostgreSQL database, you need to configure the following variables in your `terragrunt.hcl` file.

## Deployment

To deploy the Langflow PostgreSQL database, follow these steps:

1.  **Navigate to the Environment Directory:** Open your terminal and navigate to the environment directory for your deployment (e.g., `iac/postgresql/environments/prod`).
2.  **Initialize Terragrunt:** Run `terragrunt init` to initialize Terragrunt and download the necessary Terraform providers and modules.
3.  **Plan Deployment:** Execute `terragrunt plan` to generate a Terraform plan, showing the changes that will be applied to your infrastructure. Review the plan carefully to ensure it aligns with your expectations.
4.  **Apply Configuration:** If the plan is satisfactory, apply the configuration by running `terragrunt apply`. Terragrunt will execute Terraform to provision the PostgreSQL Helm chart and related resources in your Kubernetes cluster.
5.  **Monitor Deployment:** Observe the output in your terminal for any errors during the deployment process. You can also monitor the pod status in the `kubert-langflow` namespace using `kubectl get pods -n <your-postgres-namespace>`.
  
## GitOps Workflow with Atlantis

This module is designed to be managed using a GitOps workflow, leveraging Atlantis for automation.  The recommended workflow for making changes to the Langflow PostgreSQL deployment is as follows:

1.  **Fork the Repository:** Start by forking the main repository containing your Langflow infrastructure code.
2.  **Create a Feature Branch:**  Create a new branch in your forked repository for the changes you want to implement. For example, if you're adjusting resource limits, you might name your branch `adjust-postgres-resources`.
    ```bash
    git checkout -b adjust-postgres-resources
    ```
3.  **Make Code Changes:** Modify the Terraform configuration files within your feature branch to implement the desired changes (e.g., in `iac/postgresql/environments/prod/terragrunt.hcl` or `iac/postgresql/infra/variables.tf`).
4.  **Commit and Push Changes:** Commit your changes and push your feature branch to your forked repository.
    ```bash
    git add .
    git commit -m "Adjust PostgreSQL resource limits for Langflow"
    git push origin adjust-postgres-resources
    ```
5.  **Create a Pull Request (PR):** Open a pull request (PR) from your feature branch to the `master` branch of the main repository.
6.  **Atlantis Plan:** Atlantis, configured to monitor your repository, will automatically detect the new pull request. It will then execute `terragrunt plan` (or `terraform plan` if you're not using Terragrunt) for the relevant module based on the changed files in your PR. Atlantis will comment back on the PR with the plan output, showing you the proposed infrastructure changes.
7.  **Review and Approve Plan:** Review the Atlantis plan output in the pull request comments. Ensure that the planned changes are correct and as expected. If necessary, iterate on your code and push updates to your branch, which will trigger Atlantis to re-plan.
8.  **Merge Pull Request:** Once you are satisfied with the plan, and after any required approvals from your team, merge the pull request to the `master` branch.
9.  **Atlantis Apply:** Upon merging the pull request to `master`, Atlantis will automatically trigger `terragrunt apply` (or `terraform apply`) for the relevant module. Atlantis will again comment on the PR (now merged) with the apply output, confirming the infrastructure changes have been applied to your environment.

**Benefits of this GitOps Workflow:**

*   **Version Control:** All infrastructure changes are tracked in Git, providing a complete history of modifications.
*   **Collaboration and Review:** Pull requests enable code review and collaboration before changes are applied to the infrastructure, reducing errors and improving consistency.
*   **Automation:** Atlantis automates the planning and applying of infrastructure changes, streamlining the deployment process and reducing manual effort.
*   **Auditability:**  Every change is auditable through Git history and pull request logs, enhancing transparency and compliance.
*   **Disaster Recovery and Rollback:**  Infrastructure can be easily rolled back to previous versions by reverting commits in Git, simplifying disaster recovery.

By following this GitOps workflow, you can manage your Langflow PostgreSQL deployment in a reliable, auditable, and collaborative manner.

## Verification

After a successful deployment, you can verify the following:

*   **PostgreSQL Pods:** Check if the PostgreSQL pods are running and healthy in the designated namespace (e.g., `kubert-langflow`).
    ```bash
    kubectl get pods -n kubert-langflow
    ```
*   **Kubernetes Secret:** Verify that a Kubernetes `Secret` named `database-langflow-credentials` (or the name you configured) has been created in the `kubert-langflow` namespace.
    ```bash
    kubectl get secret database-langflow-credentials -n kubert-langflow -o yaml
    ```
    Inspect the secret data to ensure it contains database connection details (host, port, username, password, database name).
*   **TLS Secret:** Confirm that the TLS secret named `database-langflow-sso-tls` is also present in the `kubert-langflow` namespace and contains the TLS certificate, key, and CA certificate.
    ```bash
    kubectl get secret database-langflow-sso-tls -n kubert-langflow -o yaml
    ```
*   **Vault Secrets Engine:** Log in to your Vault UI or use the Vault CLI to check that the Database Secrets Engine is mounted at the path you configured (e.g., `database-langflow`) and that the connection and role are configured correctly.

## Customization

You can customize the PostgreSQL deployment using the input variables defined in `variables.tf`. Key customization options include:

*   **Resource Allocation:** Adjust CPU and memory requests and limits for the PostgreSQL primary container using the `primary_resources` variable to optimize performance and resource utilization.
*   **Storage Size:** Modify the persistent volume size using the `primary_storage_size` variable to accommodate your database storage needs.
*   **Helm Chart Version:**  Specify a different version of the Bitnami PostgreSQL Helm chart using the `chart_version` variable.
*   **Audit Logging:**  Configure PostgreSQL audit logging parameters (hostname logging, connection logging, etc.) using the `audit_config` variable.

<!-- BEGINNING OF PRE-COMMIT-TERRAFORM DOCS HOOK -->
## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| audit\_config | Audit logs configuration. | <pre>object({<br>    logHostname       = bool<br>    logConnections    = bool<br>    logDisconnections = bool<br>    clientMinMessages = string<br>    logTimezone       = string<br>  })</pre> | n/a | yes |
| auth\_config | Initial database configuration. | <pre>object({<br>    postgresPassword = string<br>    username = string<br>    password = string<br>    database = string<br>  })</pre> | n/a | yes |
| chart\_release\_name | Helm chart release name | `string` | n/a | yes |
| chart\_version | Helm chart version to deploy. | `string` | n/a | yes |
| cluster\_location | Cluster zone or region. | `string` | n/a | yes |
| cluster\_name | Cluster name. | `string` | n/a | yes |
| data\_external\_secret\_management\_bucket | TF state GCS bucket for External Secret management. | `string` | n/a | yes |
| data\_external\_secret\_management\_bucket\_prefix | Folder for the GCS bucket for External Secret management. | `string` | n/a | yes |
| data\_gke\_man\_after\_bucket | TF state GCS bucket for GKE management after Vault deployment. | `string` | n/a | yes |
| data\_gke\_man\_after\_bucket\_prefix | Folder for the GCS bucket for GKE management after Vault deployment. | `string` | n/a | yes |
| data\_gke\_man\_bucket | TF state GCS bucket for GKE management | `string` | n/a | yes |
| data\_gke\_man\_bucket\_prefix | Folder for the GCS bucket for GKE management | `string` | n/a | yes |
| data\_vault\_bucket | TF state GCS bucket for Vault deployment. | `string` | n/a | yes |
| data\_vault\_bucket\_prefix | Folder for the GCS bucket for Vault deployment. | `string` | n/a | yes |
| data\_vault\_config\_bucket | TF state GCS bucket for Vault configuration. | `string` | n/a | yes |
| data\_vault\_config\_bucket\_prefix | Folder for the GCS bucket for Vault configuration. | `string` | n/a | yes |
| database\_metrics\_user\_password | PostgreSQl temp password for user that access metrics. | `string` | n/a | yes |
| database\_metrics\_user\_username | PostgreSQl username for user that access metrics. | `string` | n/a | yes |
| database\_port | PostgreSQL port to access the database. | `number` | n/a | yes |
| environment | The deployment environment. | `string` | n/a | yes |
| impersonate\_account | The service account that TF used for Google provider. | `string` | n/a | yes |
| primary\_resources | Compute Resources required by the container. CPU/RAM requests/limits | <pre>object({<br>    requests = object({<br>      cpu    = string<br>      memory = string<br>    })<br>    limits = object({<br>      cpu    = string<br>      memory = string<br>    })<br>  })</pre> | n/a | yes |
| primary\_storage\_size | Size of the disk for the primary database. | `string` | n/a | yes |
| project\_id | Project ID. | `string` | n/a | yes |
| tls\_config | TLS file names in the TLS secret. | <pre>object({<br>    tls_key = string<br>    tls_crt = string<br>    tls_ca  = string<br>  })</pre> | n/a | yes |

## Outputs

| Name | Description |
|------|-------------|
| database\_name | Name of the Langflow database. |
| database\_port | Database port number. |
| database\_username | Name of the Langflow user in the Langflow database. |
| database\_username\_metrics | Username of the Metrics user. |
| temp\_password | Temporary root password for postgresql. |

<!-- END OF PRE-COMMIT-TERRAFORM DOCS HOOK -->