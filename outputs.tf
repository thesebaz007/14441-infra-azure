output "resource_group" {
  value = azurerm_resource_group.rg.name
}

output "key_vault" {
  value = azurerm_key_vault.kv.name
}

output "urls" {
  value = { for k, a in azurerm_linux_web_app.app : k => "https://${a.default_hostname}" }
}
