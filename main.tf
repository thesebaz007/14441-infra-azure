data "azurerm_client_config" "current" {}

locals {
  aspnet_env = { dev = "Development", qa = "Staging", prod = "Production" }

  apps = merge(
    { for e in var.environments : "api-${e}" => { app = "api", env = e } },
    { for e in var.environments : "web-${e}" => { app = "web", env = e } },
    { for e in var.environments : "portal-${e}" => { app = "portal", env = e } },
  )

  node_apps = ["web", "portal"]

  # F1 allows ~15 worker restarts per hour for the whole plan. An app with no package yet must not
  # crash-loop, or the plan is suspended (QuotaExceeded) and Kudu rejects the first deploy with 403.
  # .NET: no command; Oryx runs the *.runtimeconfig.json app, or the default page while empty.
  # Node: run the standalone server when it exists, else a placeholder on $PORT.
  node_start = "[ -f server.js ] && exec node server.js || exec node -e \"require('http').createServer((q,s)=>s.end('not deployed yet')).listen(process.env.PORT||8080)\""

  kv_ref = { for n in ["github-app-private-key", "github-app-client-secret", "github-webhook-secret", "portal-entra-client-secret", "web-easyauth-client-secret"] :
  n => "@Microsoft.KeyVault(VaultName=${azurerm_key_vault.kv.name};SecretName=${n})" }
}

resource "azurerm_resource_group" "rg" {
  name     = "rg-${var.prefix}-devsecops"
  location = var.location
  tags     = var.tags
}

resource "azurerm_service_plan" "plan" {
  name                = "asp-${var.prefix}-devsecops"
  resource_group_name = azurerm_resource_group.rg.name
  location            = var.app_location
  os_type             = "Linux"
  sku_name            = var.plan_sku
  tags                = var.tags
}

resource "azurerm_linux_web_app" "app" {
  for_each = local.apps

  name                = "app-${var.prefix}-${each.key}"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_service_plan.plan.location
  service_plan_id     = azurerm_service_plan.plan.id
  https_only          = true
  tags                = merge(var.tags, { app = each.value.app, environment = each.value.env })

  identity {
    type = "SystemAssigned"
  }


  site_config {
    always_on                         = false # not available on F1
    ftps_state                        = "Disabled"
    minimum_tls_version               = "1.2"
    http2_enabled                     = true
    app_command_line                  = each.value.app == "api" ? "" : local.node_start
    health_check_path                 = each.value.app == "api" ? "/health" : "/api/health"
    health_check_eviction_time_in_min = 10

    application_stack {
      dotnet_version = each.value.app == "api" ? "10.0" : null
      node_version   = contains(local.node_apps, each.value.app) ? "22-lts" : null
    }
  }

  app_settings = merge(
    {
      APP_ENVIRONMENT                = each.value.env
      SCM_DO_BUILD_DURING_DEPLOYMENT = "false" # the artifact is already built (build once)
    },
    each.value.app == "api" ? {
      ASPNETCORE_ENVIRONMENT = local.aspnet_env[each.value.env]
    } : {},
    contains(local.node_apps, each.value.app) ? {
      HOSTNAME = "0.0.0.0"
      NODE_ENV = "production"
    } : {},
    # Org portal (thesebaz007/14441-portal-nextjs): GitHub App settings + Key Vault references.
    each.value.app == "portal" ? {
      GITHUB_ORG               = var.github_org
      GITHUB_APP_ID            = var.github_app_id
      GITHUB_APP_CLIENT_ID     = var.github_app_client_id
      PORTAL_URL               = "https://app-${var.prefix}-${each.key}.azurewebsites.net"
      OPS_REPO                 = "14441-portal-nextjs"
      WIKI_REPO                = "14441-wiki"
      DOCS_TOPIC               = "docs"
      STALE_DAYS               = "30"
      PORTAL_TIMEZONE          = "America/Bogota"
      GITHUB_APP_PRIVATE_KEY   = local.kv_ref["github-app-private-key"]
      GITHUB_APP_CLIENT_SECRET = local.kv_ref["github-app-client-secret"]
      GITHUB_WEBHOOK_SECRET    = local.kv_ref["github-webhook-secret"]
      SESSION_SECRET           = "@Microsoft.KeyVault(VaultName=${azurerm_key_vault.kv.name};SecretName=session-secret-${each.value.env})"
      # Sign-in with Entra ID (OIDC in the portal code). AUTH_PROVIDER=github brings back GitHub OAuth.
      AUTH_PROVIDER       = "entra"
      ENTRA_TENANT_ID     = data.azurerm_client_config.current.tenant_id
      ENTRA_CLIENT_ID     = var.portal_entra_client_id
      ENTRA_CLIENT_SECRET = local.kv_ref["portal-entra-client-secret"]
    } : {},
    # Sample web: App Service Authentication (Easy Auth) with Entra ID reads its secret from this setting.
    each.value.app == "web" ? {
      MICROSOFT_PROVIDER_AUTHENTICATION_SECRET = local.kv_ref["web-easyauth-client-secret"]
    } : {},
  )

  # Easy Auth only on the sample web: Entra ID sign-in in front of the app, no code. Only users assigned
  # to the enterprise app web-14441-easyauth get in (assignment required).
  dynamic "auth_settings_v2" {
    for_each = each.value.app == "web" ? [1] : []
    content {
      auth_enabled           = true
      require_authentication = true
      unauthenticated_action = "RedirectToLoginPage"
      default_provider       = "azureactivedirectory"
      excluded_paths         = ["/api/health", "/api/version"]

      active_directory_v2 {
        client_id                  = var.web_easyauth_client_id
        tenant_auth_endpoint       = "https://login.microsoftonline.com/${data.azurerm_client_config.current.tenant_id}/v2.0"
        client_secret_setting_name = "MICROSOFT_PROVIDER_AUTHENTICATION_SECRET"
      }

      login {
        token_store_enabled = true
      }
    }
  }

  logs {
    http_logs {
      file_system {
        retention_in_days = 3
        retention_in_mb   = 35
      }
    }
  }

  lifecycle {
    # The pipeline owns the deployed package; Terraform owns configuration.
    ignore_changes = [tags["hidden-link: /app-insights-resource-id"]]
  }
}

resource "azurerm_key_vault" "kv" {
  name                       = "kv-${var.prefix}-devsecops"
  resource_group_name        = azurerm_resource_group.rg.name
  location                   = azurerm_resource_group.rg.location
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  rbac_authorization_enabled = true
  soft_delete_retention_days = 7
  purge_protection_enabled   = false
  tags                       = var.tags
}

# Whoever runs Terraform can seed secrets.
resource "azurerm_role_assignment" "kv_officer" {
  scope                = azurerm_key_vault.kv.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = data.azurerm_client_config.current.object_id
}

# The portal and the sample web (Easy Auth secret) read secrets; the API needs none.
resource "azurerm_role_assignment" "kv_reader" {
  for_each             = { for k, v in local.apps : k => v if v.app != "api" }
  scope                = azurerm_key_vault.kv.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_linux_web_app.app[each.key].identity[0].principal_id
}

# GitHub OIDC deployer: least privilege on this resource group only.
resource "azurerm_role_assignment" "deployer" {
  count                = var.deployer_principal_id == "" ? 0 : 1
  scope                = azurerm_resource_group.rg.id
  role_definition_name = "Website Contributor"
  principal_id         = var.deployer_principal_id
}
