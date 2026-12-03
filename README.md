# 14441-infra-azure

Terraform for the Azure side of the DevSecOps standard (phase 2): one free Linux App Service plan,
nine web apps (`app-14441-{api,web,portal}-{dev,qa,prod}`) and a Key Vault for the portal secrets.

| Resource | Name | Cost |
|---|---|---|
| Resource group | `rg-14441-devsecops` (East US 2) | — |
| App Service plan (Linux) | `asp-14441-devsecops` | **F1, free** |
| Web apps | `app-14441-api-*` (.NET 10), `app-14441-web-*` (Node 22, sample front), `app-14441-portal-*` (Node 22, org portal) | included (F1 allows up to 10 apps per plan) |
| Key Vault (RBAC) | `kv-14441-devsecops` | cents/month |

> F1 limits: no deployment slots, no Always On (cold starts), 60 CPU minutes/day per app. Fine for validating the flow.

## Usage

```bash
az login --scope https://graph.microsoft.com/.default
cp terraform.tfvars.example terraform.tfvars    # set subscription_id
terraform init && terraform plan -out tf.tfplan && terraform apply tf.tfplan
scripts/seed-secrets.sh kv-14441-devsecops ../14441-nextjs-app.*.private-key.pem ../client-secret.txt
```

## Security
- Terraform state contains **no secret values**: secrets are seeded straight into Key Vault by `scripts/seed-secrets.sh`.
- Web apps read secrets through **Key Vault references** with their system-assigned identity (*Key Vault Secrets User*); only the `portal` apps get that role.
- GitHub deploys with **OIDC** (`gh-14441-deployer`, *Website Contributor* on this resource group only). Set `deployer_principal_id` to grant it.
- State is local for the PoC (gitignored). For production move it to an `azurerm` backend (storage account with versioning and a lock).
