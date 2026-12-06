terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

provider "azurerm" {
  features {}
}

locals {
  storage_blob_host = var.create_storage_account ? azurerm_storage_account.avatar_storage[0].primary_blob_host : "${var.storage_account_name}.blob.core.windows.net"
}

# 1. Resource Group
resource "azurerm_resource_group" "main" {
  name     = var.resource_group_name
  location = var.location

  tags = {
    Project   = "GamePemadam-AccountPortal"
    ManagedBy = "Terraform"
  }
}

# 2. Networking: Virtual Network, Subnet, & Network Security Group
resource "azurerm_virtual_network" "vnet" {
  name                = "vnet-gamepemadam"
  address_space       = ["10.0.0.0/16"]
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
}

resource "azurerm_subnet" "app_subnet" {
  name                 = "subnet-app"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = ["10.0.1.0/24"]
}

resource "azurerm_network_security_group" "nsg" {
  name                = "nsg-gamepemadam"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name

  security_rule {
    name                       = "Allow-HTTP-80"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "80"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "Allow-HTTPS-443"
    priority                   = 105
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "443"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "Allow-SSH-22-Admin"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = var.admin_ssh_cidr
    destination_address_prefix = "*"
  }
}

resource "azurerm_subnet_network_security_group_association" "subnet_nsg" {
  subnet_id                 = azurerm_subnet.app_subnet.id
  network_security_group_id = azurerm_network_security_group.nsg.id
}

# 3. Azure Standard Load Balancer, Health Probe (/health), Outbound SNAT & SSH NAT Rules
resource "azurerm_public_ip" "lb_pip" {
  name                = "pip-lb-gamepemadam"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  allocation_method   = "Static"
  sku                 = "Standard"
}

resource "azurerm_lb" "main" {
  name                = "lb-gamepemadam"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  sku                 = "Standard"

  frontend_ip_configuration {
    name                 = "PublicFrontend"
    public_ip_address_id = azurerm_public_ip.lb_pip.id
  }
}

resource "azurerm_lb_backend_address_pool" "vm_pool" {
  loadbalancer_id = azurerm_lb.main.id
  name            = "backend-vm-pool"
}

resource "azurerm_lb_probe" "http_health" {
  loadbalancer_id     = azurerm_lb.main.id
  name                = "http-health-probe"
  protocol            = "Http"
  port                = 80
  request_path        = "/health"
  interval_in_seconds = 5
  number_of_probes    = 2
}

resource "azurerm_lb_rule" "http_rule" {
  loadbalancer_id                = azurerm_lb.main.id
  name                           = "Allow-HTTP-LB"
  protocol                       = "Tcp"
  frontend_port                  = 80
  backend_port                   = 80
  frontend_ip_configuration_name = "PublicFrontend"
  backend_address_pool_ids       = [azurerm_lb_backend_address_pool.vm_pool.id]
  probe_id                       = azurerm_lb_probe.http_health.id
  load_distribution              = "Default"
  idle_timeout_in_minutes        = 4
  disable_outbound_snat          = true
}

# Explicit Outbound Rule agar VM tanpa Public IP tetap dapat akses internet (apt/git/Docker/Supabase/Blob)
resource "azurerm_lb_outbound_rule" "outbound_internet" {
  name                     = "outbound-internet-snat"
  loadbalancer_id          = azurerm_lb.main.id
  protocol                 = "All"
  backend_address_pool_id  = azurerm_lb_backend_address_pool.vm_pool.id
  allocated_outbound_ports = 1024

  frontend_ip_configuration {
    name = "PublicFrontend"
  }
}

# SSH Inbound NAT Rules (port 2201 -> VM 1, port 2202 -> VM 2) untuk maintenance & demo failover
resource "azurerm_lb_nat_rule" "vm_ssh" {
  count                          = var.vm_count
  resource_group_name            = azurerm_resource_group.main.name
  loadbalancer_id                = azurerm_lb.main.id
  name                           = "ssh-${var.vm_prefix}-${count.index + 1}"
  protocol                       = "Tcp"
  frontend_port                  = 2201 + count.index
  backend_port                   = 22
  frontend_ip_configuration_name = "PublicFrontend"
}

# 4. Compute: Multi-Instance Azure Linux VM Pool (Ubuntu 24.04 + Docker Auto-Deploy)
resource "azurerm_network_interface" "vm_nic" {
  count               = var.vm_count
  name                = "${var.vm_prefix}-${count.index + 1}-nic"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.app_subnet.id
    private_ip_address_allocation = "Dynamic"
  }
}

resource "azurerm_network_interface_backend_address_pool_association" "nic_lb" {
  count                   = var.vm_count
  network_interface_id    = azurerm_network_interface.vm_nic[count.index].id
  ip_configuration_name   = "internal"
  backend_address_pool_id = azurerm_lb_backend_address_pool.vm_pool.id
}

resource "azurerm_network_interface_nat_rule_association" "nic_ssh" {
  count                 = var.vm_count
  network_interface_id  = azurerm_network_interface.vm_nic[count.index].id
  ip_configuration_name = "internal"
  nat_rule_id           = azurerm_lb_nat_rule.vm_ssh[count.index].id
}

resource "azurerm_linux_virtual_machine" "app_vm" {
  count                 = var.vm_count
  name                  = "${var.vm_prefix}-${count.index + 1}"
  resource_group_name   = azurerm_resource_group.main.name
  location              = azurerm_resource_group.main.location
  size                  = var.vm_size
  admin_username        = var.admin_username
  network_interface_ids = [azurerm_network_interface.vm_nic[count.index].id]

  admin_ssh_key {
    username   = var.admin_username
    public_key = var.ssh_public_key
  }

  os_disk {
    name                 = "${var.vm_prefix}-${count.index + 1}-osdisk"
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }

  custom_data = base64encode(<<-EOF
    #!/bin/bash
    set -euo pipefail

    # 1. Tambah 2 GB swapfile agar docker build aman di Standard_B1s (1 GiB RAM)
    if [ ! -f /swapfile ]; then
      fallocate -l 2G /swapfile
      chmod 600 /swapfile
      mkswap /swapfile
      swapon /swapfile
      echo '/swapfile none swap sw 0 0' >> /etc/fstab
    fi

    # 2. Install Docker & Git (tunggu apt/dpkg lock jika cloud-init unattended-upgrades berjalan)
    export DEBIAN_FRONTEND=noninteractive
    apt-get -o DPkg::Lock::Timeout=60 update -y
    apt-get -o DPkg::Lock::Timeout=60 install -y docker.io git curl
    systemctl enable docker
    systemctl start docker
    usermod -aG docker ${var.admin_username}

    # 3. Simpan konfigurasi .env kontainer
    cat <<'ENVEOF' > /opt/game-portal.env
    PORT=3000
    NODE_ENV=production
    SERVER_INSTANCE=VM-${count.index + 1}
    FORCE_CONNECTION_CLOSE=${var.force_connection_close ? "true" : "false"}
    SUPABASE_URL=${var.supabase_url}
    SUPABASE_SERVICE_ROLE_KEY=${var.supabase_service_role_key}
    AZURE_STORAGE_CONNECTION_STRING=${var.azure_storage_connection_string}
    AZURE_CONTAINER_NAME=${var.avatar_container_name}
    JWT_SECRET=${var.jwt_secret}
    JWT_EXPIRES_IN=7d
    ENCRYPTION_SECRET=${var.encryption_secret}
    ENVEOF
    chmod 600 /opt/game-portal.env

    # 4. Sediakan skrip deploy ulang agar mudah dijalankan via SSH kapan saja
    cat <<'SCRIPTEOF' > /usr/local/bin/deploy-portal.sh
    #!/bin/bash
    set -euo pipefail
    REPO_URL="${var.git_repo_url}"
    GIT_BRANCH="${var.git_branch}"
    APP_SUBDIR="${var.app_subdir}"

    rm -rf /opt/repo
    if ! git clone --depth 1 --filter=blob:none --sparse --branch "$GIT_BRANCH" "$REPO_URL" /opt/repo; then
      rm -rf /opt/repo
      git clone --depth 1 --branch "$GIT_BRANCH" "$REPO_URL" /opt/repo
    else
      cd /opt/repo
      git sparse-checkout set --cone "$APP_SUBDIR"
    fi

    cd "/opt/repo/$APP_SUBDIR"
    docker build --target production -t game-portal .
    docker rm -f portal-app || true
    docker run -d --restart always --name portal-app -p 80:3000 --env-file /opt/game-portal.env game-portal
    SCRIPTEOF
    chmod +x /usr/local/bin/deploy-portal.sh

    # 5. Jalankan kontainer otomatis jika kredensial Supabase sudah diisi di terraform.tfvars
    if grep -q '^SUPABASE_URL=http' /opt/game-portal.env && grep -q '^SUPABASE_SERVICE_ROLE_KEY=.' /opt/game-portal.env; then
      /usr/local/bin/deploy-portal.sh > /var/log/deploy-portal.log 2>&1 || true
    fi
  EOF
  )
}

# 5. Object Storage & Edge Delivery: Azure Blob Storage + Azure Front Door CDN
# Default create_storage_account = false untuk mewarisi akun Storage yang sudah ada (gamestorage1) tanpa bentrok nama global
resource "azurerm_storage_account" "avatar_storage" {
  count                    = var.create_storage_account ? 1 : 0
  name                     = var.storage_account_name
  resource_group_name      = azurerm_resource_group.main.name
  location                 = azurerm_resource_group.main.location
  account_tier             = "Standard"
  account_replication_type = "LRS"
  account_kind             = "StorageV2"
  access_tier              = "Hot"
}

resource "azurerm_storage_container" "avatars" {
  count                 = var.create_storage_account ? 1 : 0
  name                  = var.avatar_container_name
  storage_account_id    = azurerm_storage_account.avatar_storage[0].id
  container_access_type = "private"
}

resource "azurerm_cdn_frontdoor_profile" "cdn" {
  count               = var.enable_frontdoor_cdn ? 1 : 0
  name                = "afd-gamepemadam"
  resource_group_name = azurerm_resource_group.main.name
  sku_name            = "Standard_AzureFrontDoor"
}

resource "azurerm_cdn_frontdoor_endpoint" "avatar_cdn" {
  count                    = var.enable_frontdoor_cdn ? 1 : 0
  name                     = "cdn-gamepemadam-avatars"
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.cdn[0].id
}

resource "azurerm_cdn_frontdoor_origin_group" "blob_group" {
  count                    = var.enable_frontdoor_cdn ? 1 : 0
  name                     = "og-blob-avatars"
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.cdn[0].id

  load_balancing {
    sample_size                 = 4
    successful_samples_required = 3
  }
}

resource "azurerm_cdn_frontdoor_origin" "blob_origin" {
  count                          = var.enable_frontdoor_cdn ? 1 : 0
  name                           = "origin-gamestorage"
  cdn_frontdoor_origin_group_id  = azurerm_cdn_frontdoor_origin_group.blob_group[0].id
  enabled                        = true
  host_name                      = local.storage_blob_host
  http_port                      = 80
  https_port                     = 443
  origin_host_header             = local.storage_blob_host
  priority                       = 1
  weight                         = 100
  certificate_name_check_enabled = true
}

resource "azurerm_cdn_frontdoor_route" "blob_route" {
  count                         = var.enable_frontdoor_cdn ? 1 : 0
  name                          = "route-avatars-cache"
  cdn_frontdoor_endpoint_id     = azurerm_cdn_frontdoor_endpoint.avatar_cdn[0].id
  cdn_frontdoor_origin_group_id = azurerm_cdn_frontdoor_origin_group.blob_group[0].id
  cdn_frontdoor_origin_ids      = [azurerm_cdn_frontdoor_origin.blob_origin[0].id]

  supported_protocols    = ["Http", "Https"]
  patterns_to_match      = ["/avatars/*"]
  forwarding_protocol    = "HttpsOnly"
  link_to_default_domain = true
}
