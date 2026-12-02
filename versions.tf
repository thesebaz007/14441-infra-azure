terraform {
  required_version = ">= 1.9"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.15"
    }
  }
  # Local state for the PoC. Production: azurerm backend in a storage account with
  # versioning + lock (see README). State holds NO secret values: secrets are seeded
  # into Key Vault by scripts/seed-secrets.sh, outside Terraform.
}

provider "azurerm" {
  features {
    key_vault {
      purge_soft_delete_on_destroy = false
    }
  }
  subscription_id = var.subscription_id
}
