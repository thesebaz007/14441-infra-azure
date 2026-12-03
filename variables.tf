variable "subscription_id" {
  description = "Target subscription."
  type        = string
}

variable "location" {
  description = "Region of the resource group and the Key Vault."
  type        = string
  default     = "eastus2"
}

variable "app_location" {
  description = "Region of the App Service plan and web apps. F1 quota is per region: eastus2 has 0 in this subscription, westus2 has F1."
  type        = string
  default     = "westus2"
}

variable "prefix" {
  description = "Naming prefix: app-<prefix>-<app>-<env>."
  type        = string
  default     = "14441"
}

variable "environments" {
  type    = list(string)
  default = ["dev", "qa", "prod"]
}

variable "plan_sku" {
  description = "F1 is free (no slots, no Always On, 60 CPU min/day). Use B1/P0v3 for real workloads."
  type        = string
  default     = "F1"
}

variable "github_org" {
  type    = string
  default = "thesebaz007"
}

variable "github_app_id" {
  description = "GitHub App id used by the portal (not secret)."
  type        = string
  default     = "6033017"
}

variable "github_app_client_id" {
  description = "GitHub App client id (not secret)."
  type        = string
  default     = "Iv23lifp6IJHymizhQFy"
}

variable "portal_entra_client_id" {
  description = "Client id of the Entra app registration portal-14441-sso (portal OIDC sign-in, not secret)."
  type        = string
  default     = "94e9dc2a-867b-4cde-920f-b7e0d93e37c9"
}

variable "web_easyauth_client_id" {
  description = "Client id of the Entra app registration web-14441-easyauth (Easy Auth on the sample web, not secret)."
  type        = string
  default     = "6290517d-af7a-48e1-80db-2216f0e76607"
}

variable "deployer_principal_id" {
  description = "Object id of the GitHub OIDC service principal (gh-14441-deployer). Empty = skip role assignment."
  type        = string
  default     = ""
}

variable "tags" {
  type = map(string)
  default = {
    project    = "14441-devsecops"
    managed-by = "terraform"
  }
}
