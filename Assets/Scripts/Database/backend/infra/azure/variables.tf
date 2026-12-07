variable "location" {
  description = "Region Azure untuk seluruh resource"
  type        = string
  default     = "East US"
}

variable "resource_group_name" {
  description = "Nama Azure Resource Group"
  type        = string
  default     = "rg-gamepemadam-cloud"
}

variable "vm_count" {
  description = "Jumlah instance VM backend di belakang Load Balancer"
  type        = number
  default     = 2
}

variable "vm_prefix" {
  description = "Prefix penamaan Azure Linux VM"
  type        = string
  default     = "vm-game"
}

variable "vm_size" {
  description = "Ukuran VM compute"
  type        = string
  default     = "Standard_B1s"
}

variable "admin_username" {
  description = "Username SSH Ubuntu VM"
  type        = string
  default     = "azureuser"
}

variable "ssh_public_key" {
  description = "Public SSH key untuk autentikasi VM"
  type        = string
}

variable "admin_ssh_cidr" {
  description = "CIDR IP publik admin untuk akses SSH (gunakan IP publik kamu/32)"
  type        = string
  default     = "203.0.113.10/32"
}

variable "create_storage_account" {
  description = "Set false untuk mewarisi Storage Account yang sudah ada (gamestorage1); true untuk membuat baru"
  type        = bool
  default     = false
}

variable "storage_account_name" {
  description = "Nama Storage Account Azure Blob (harus unik global bila create_storage_account = true)"
  type        = string
  default     = "gamestorage1"
}

variable "avatar_container_name" {
  description = "Nama container Azure Blob untuk foto profil"
  type        = string
  default     = "avatars"
}

variable "enable_frontdoor_cdn" {
  description = "Aktifkan Azure Front Door CDN (akun Azure for Students/Free Trial memblokir Front Door; default false)"
  type        = bool
  default     = false
}

variable "git_repo_url" {
  description = "URL Git repository aplikasi backend untuk auto-deploy saat VM menyala"
  type        = string
  default     = "https://github.com/Cahya815/GameDevUnityProject.git"
}

variable "git_branch" {
  description = "Branch Git yang akan di-deploy ke VM Azure"
  type        = string
  default     = "cloud/azure-ha-demo"
}

variable "app_subdir" {
  description = "Subdirektori backend di dalam repository Git"
  type        = string
  default     = "Assets/Scripts/Database/backend"
}

variable "force_connection_close" {
  description = "Set true agar backend mengirim Connection: close sehingga demo Load Balancer L4 lebih mudah berpindah VM"
  type        = bool
  default     = true
}

variable "supabase_url" {
  description = "URL Project Supabase"
  type        = string
  default     = ""
}

variable "supabase_service_role_key" {
  description = "Supabase Service Role Key"
  type        = string
  default     = ""
  sensitive   = true
}

variable "azure_storage_connection_string" {
  description = "Azure Storage Connection String (wariskan dari gamestorage1)"
  type        = string
  default     = "UseDevelopmentStorage=true;"
  sensitive   = true
}

variable "jwt_secret" {
  description = "Secret penandatangan JWT"
  type        = string
  default     = "change-this-jwt-secret"
  sensitive   = true
}

variable "encryption_secret" {
  description = "Secret enkripsi AES-256"
  type        = string
  default     = "change-this-encryption-secret"
  sensitive   = true
}
