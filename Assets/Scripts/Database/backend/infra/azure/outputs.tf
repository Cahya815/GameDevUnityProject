output "portal_url" {
  description = "URL utama Web Dashboard & API melalui Azure Load Balancer"
  value       = "http://${azurerm_public_ip.lb_pip.ip_address}"
}

output "health_check_url" {
  description = "Endpoint Health Check untuk memantau node VM aktif"
  value       = "http://${azurerm_public_ip.lb_pip.ip_address}/health"
}

output "load_balancer_public_ip" {
  description = "Alamat IP Publik Azure Load Balancer"
  value       = azurerm_public_ip.lb_pip.ip_address
}

output "ssh_commands" {
  description = "Perintah SSH langsung ke masing-masing VM melalui NAT Rule Load Balancer"
  value       = [for idx in range(var.vm_count) : "ssh -p ${2201 + idx} ${var.admin_username}@${azurerm_public_ip.lb_pip.ip_address}"]
}

output "cdn_endpoint_hostname" {
  description = "Hostname Azure Front Door CDN untuk caching avatar"
  value       = var.enable_frontdoor_cdn ? "https://${azurerm_cdn_frontdoor_endpoint.avatar_cdn[0].host_name}" : "Disabled (direct Azure Blob SAS)"
}

output "storage_account_blob_endpoint" {
  description = "Endpoint origin Azure Blob Storage"
  value       = "https://${local.storage_blob_host}"
}

output "avatar_container_name" {
  description = "Nama container Azure Blob untuk foto avatar"
  value       = var.avatar_container_name
}
