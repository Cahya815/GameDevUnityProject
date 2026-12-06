# 🚀 Panduan Lengkap Deploy & Demo Multi-VM Azure (`cloud/azure-ha-demo`)

Panduan langkah demi langkah untuk **menjalankan arsitektur lengkap** sistem **Fire Crew / Game Pemadam** di Microsoft Azure:
- **Azure Virtual Network (`vnet-gamepemadam`) & NSG (`nsg-gamepemadam`)**
- **Azure Standard Load Balancer (`lb-gamepemadam`)** dengan **Health Probe `/health`**, **Outbound SNAT**, dan **SSH NAT (`2201` & `2202`)**
- **2x Azure Linux VM (`vm-game-1` & `vm-game-2`, Ubuntu 24.04 + Docker)** yang otomatis menjalankan **Web Portal + Backend API**
- **Azure Blob Storage (`gamestorage1` / `avatars`)** yang diwarisi langsung tanpa konflik nama global
- **Azure Front Door CDN (`afd-gamepemadam`)** (opsional via toggle Terraform)
- **Supabase PostgreSQL** untuk akun (`users`) & skor (`game_logs`)
- **Monitor Live Node (`VM-1` / `VM-2`) & Demo Failover** langsung di Dashboard Web

---

## 📋 Prasyarat Sebelum Mulai

Pastikan tool berikut terpasang di Windows:
1. **Git** (`git --version`)
2. **Terraform >= 1.9** (terpasang: jalankan `terraform -version`)
3. **Docker Desktop** (opsional, untuk tes simulasi multi-VM gratis di laptop sebelum ke Azure)
4. **Azure CLI (`az`)** — belum terpasang di mesin ini? Pasang lewat **PowerShell (Admin/User)** lalu buka terminal baru:
   ```powershell
   winget install -e --id Microsoft.AzureCLI
   ```

---

## Tahap 1 — Uji Simulasi Multi-VM Lokal Gratis (Opsional, Sebelum Azure)

Sebelum menyentuh Azure, kamu bisa langsung mencoba UI baru **Monitor Node Load Balancer (`VM-1` & `VM-2`)** dan skenario **tutup VM-1 -> pindah ke VM-2** di laptop menggunakan Docker Desktop:

```powershell
cd "d:\AREAS\3D\game\GamePemadam\Isometric\My project\Assets\Scripts\Database\backend"
docker compose -f docker-compose.ha.yml up --build
```

1. Buka `http://localhost:8080/` di browser.
2. Perhatikan badge **`Node: VM-1`** / **`Node: VM-2`** di pojok kanan atas dan panel **Monitor Node Load Balancer (Live Trace)** di bagian bawah.
3. Klik **`⚡ Uji Distribusi (6x Request)`** atau lakukan Login/Register 2 kali -> Nginx L7 lokal membagi request bergantian `VM-1` dan `VM-2`.
4. **Simulasi tutup VM 1:**
   ```powershell
   docker stop game-vm-1
   ```
   Lalu login lagi atau klik **Uji Distribusi** -> semua request langsung otomatis ditangani **`VM-2`**.
5. Selesai tes lokal, matikan semua kontainer simulasi:
   ```powershell
   docker compose -f docker-compose.ha.yml down
   ```

---

## Tahap 2 — Commit & Push Branch Baru ke GitHub

VM Azure (`vm-game-1` dan `vm-game-2`) akan men-clone source code dari GitHub branch **`cloud/azure-ha-demo`**.

> [!CAUTION]
> File `Assets/Scripts/Database/backend/.env` sebelumnya sudah pernah ter-track di branch `main`. **Jangan ubah atau tambahkan secret baru ke commit**, dan pastikan `terraform.tfvars` (yang sudah masuk `.gitignore`) tidak pernah di-stage/commit ke GitHub.

Jalankan dari root repo (`d:\AREAS\3D\game\GamePemadam\Isometric\My project`):

```powershell
cd "d:\AREAS\3D\game\GamePemadam\Isometric\My project"
git status
git add .
git commit -m "feat(cloud): add multi-VM node monitor, HA simulation, and automated Azure Terraform deployment"
git push -u origin cloud/azure-ha-demo
```

---

## Tahap 3 — Login Azure CLI, Daftarkan Provider, & Buat SSH Key

Buka PowerShell baru:

```powershell
# 1. Login ke akun Azure (pilih akun Azure for Students kamu)
az login

# 2. Pastikan subscription aktif
az account show --query "{name:name, id:id, state:state}" -o table

# 3. Daftarkan resource provider yang dipakai Terraform (aman dijalankan ulang)
az provider register --namespace Microsoft.Compute
az provider register --namespace Microsoft.Network
az provider register --namespace Microsoft.Storage
az provider register --namespace Microsoft.Cdn
```

*(Tunggu ~30 detik sampai status provider terdaftar, bisa dicek dengan `az provider show -n Microsoft.Cdn --query registrationState -o tsv` -> hasil `Registered`.)*

Buat sepasang **SSH key** khusus akses `vm-game-1` dan `vm-game-2` (jika belum punya):

```powershell
ssh-keygen -t ed25519 -f "$HOME\.ssh\azure_game_key" -N '""'
Get-Content "$HOME\.ssh\azure_game_key.pub"
```

Salin seluruh output baris `ssh-ed25519 AAAA...` untuk tahap berikutnya.

Cek IP publik internet laptopmu saat ini (opsional, untuk mengunci akses SSH port 22 di NSG):

```powershell
curl.exe -s ifconfig.me
```

---

## Tahap 4 — Siapkan Konfigurasi `terraform.tfvars`

Masuk ke folder Terraform Azure:

```powershell
cd "d:\AREAS\3D\game\GamePemadam\Isometric\My project\Assets\Scripts\Database\backend\infra\azure"
Copy-Item terraform.tfvars.example terraform.tfvars
```

Buka **`terraform.tfvars`** dan isi variabel berikut:
1. **`ssh_public_key`**: Tempel isi `azure_game_key.pub`.
2. **`admin_ssh_cidr`**: Isi `"<IP_LAPTOP_KAMU>/32"` (atau `"*"` sementara saat demo agar tidak gagal SSH jika IP hotspot sering berubah).
3. **`create_storage_account = false`** & **`storage_account_name = "gamestorage1"`**:
   - Pengaturan ini **mewarisi `gamestorage1` yang sudah ada** tanpa error bentrok nama global dan **tidak akan menghapus foto avatar lama** saat nanti `terraform destroy`.
4. **`enable_frontdoor_cdn = true`**:
   - Biarkan `true` untuk arsitektur lengkap dengan Azure Front Door CDN (atau ubah ke `false` jika ingin deploy cepat VM + Load Balancer saja).
5. **Isi secret dari `Database/backend/.env` lokal kamu:**
   - `supabase_url`
   - `supabase_service_role_key`
   - `azure_storage_connection_string` *(connection string `gamestorage1`)*
   - `jwt_secret`
   - `encryption_secret`

---

## Tahap 5 — Terbangkan Infrastruktur di Azure (`terraform apply`)

Masih di folder `infra/azure`:

```powershell
# 1. Unduh provider azurerm (~> 4.0)
terraform init

# 2. Validasi dan lihat daftar resource yang akan dibuat
terraform validate
terraform plan

# 3. Buat seluruh infrastruktur di Azure
terraform apply
```

Ketik `yes` saat diminta konfirmasi. Proses pembuatan Azure Load Balancer, 2 VM, dan Front Door memakan waktu **±3–5 menit**.

Setelah `terraform apply` selesai, tampilkan alamat IP & perintah SSH:

```powershell
terraform output
```

> [!NOTE]
> Saat VM pertama kali menyala (`cloud-init`), masing-masing VM otomatis membuat 2 GB swap, meng-install Docker, men-clone repo branch `cloud/azure-ha-demo`, mem-build image Docker, lalu menjalankan container `portal-app` dengan label **`VM-1`** pada `vm-game-1` dan **`VM-2`** pada `vm-game-2`. Proses build di dalam VM membutuhkan waktu **±2–4 menit tambahan** setelah `terraform apply` selesai.

Untuk memantau progres build di dalam masing-masing VM lewat SSH NAT Rule:

```powershell
# Cek VM 1 (ganti <LB_IP> dengan load_balancer_public_ip)
ssh -i "$HOME\.ssh\azure_game_key" -p 2201 azureuser@<LB_IP> "sudo tail -n 30 /var/log/deploy-portal.log; sudo docker ps"

# Cek VM 2
ssh -i "$HOME\.ssh\azure_game_key" -p 2202 azureuser@<LB_IP> "sudo tail -n 30 /var/log/deploy-portal.log; sudo docker ps"
```

Jika keduanya sudah menunjukkan container `portal-app` status `Up`, cek lewat PowerShell:

```powershell
curl.exe -i http://<LB_IP>/health
```

Perhatikan header HTTP `X-Handled-By: VM-1` atau `VM-2` pada responsnya!

---

## Tahap 6 — Demo Multi-VM & Failover (`Tutup VM-1 -> Pindah ke VM-2`)

### A. Pembuktian Kedua VM Beroperasi
1. Buka `http://<LB_IP>/` di browser.
2. Perhatikan di pojok kanan atas muncul badge **`Node: VM-1`** atau **`Node: VM-2`**.
3. Di bagian bawah portal, lihat panel **Monitor Node Load Balancer (Live Trace)**.
4. Karena backend dikonfigurasi `FORCE_CONNECTION_CLOSE=true`, tiap request membuka port koneksi TCP baru agar 5-tuple hash Azure Load Balancer dapat membagi request.
5. Lakukan **Login / Register 2x**, lalu tekan tombol **`⚡ Uji Distribusi (6x Request)`** (bisa juga buka browser kedua / Incognito agar port & sesi baru bervariasi) -> di **Statistik Distribusi per Node** akan terlihat request mendarat di **`VM-1`** dan **`VM-2`**.

### B. Pembuktian Failover ("Tutup VM 1 -> Pindah ke VM Lainnya")
1. **Matikan `VM-1`** dengan salah satu cara ini:
   - **Cara Cepat (SSH ke container VM-1 via port `2201`):**
     ```powershell
     ssh -i "$HOME\.ssh\azure_game_key" -p 2201 azureuser@<LB_IP> "sudo docker stop portal-app"
     ```
   - **Cara Azure Portal:** Buka [portal.azure.com](https://portal.azure.com) ➡️ **Virtual machines** ➡️ pilih **`vm-game-1`** ➡️ klik **Stop**.
2. Tunggu **±10–15 detik** (Azure Load Balancer Health Probe memeriksa `/health` setiap 5 detik × 2 kegagalan).
3. Kembali ke browser `http://<LB_IP>/`:
   - Lakukan **Login**, upload avatar / ubah nickname, atau klik **`⚡ Uji Distribusi (6x Request)`**.
   - **Hasil:** Aplikasi tetap online 100%, dan seluruh log di Dashboard otomatis menunjukkan **`→ VM-2`**!
4. **Nyalakan kembali `VM-1`** setelah demo selesai:
   ```powershell
   ssh -i "$HOME\.ssh\azure_game_key" -p 2201 azureuser@<LB_IP> "sudo docker start portal-app"
   ```
   *(Atau klik **Start** pada `vm-game-1` di Azure Portal.)*

---

## Tahap 7 — Uji Koneksi dari Unity 3D Game Client

1. Buka project Unity, pilih GameObject yang memiliki komponen `EC2Client` ([EC2Client.cs](file:///d:/AREAS/3D/game/GamePemadam/Isometric/My%20project/Assets/Scripts/Database/EC2Client.cs)).
2. Di Inspector, ubah field **`apiBaseUrl`** dari `http://localhost:3000` menjadi:
   ```text
   http://<LB_IP>
   ```
   *(Tanpa slash `/` di akhir.)*
3. Jalankan **Play Mode** di Unity:
   - Lakukan **Register / Login** dengan akun yang sama seperti di Web Portal.
   - Mainkan simulasi pemadaman -> skor misi dikirim ke `POST /v1/saves` dan Leaderboard diambil dari `GET /v1/leaderboard/top` melalui Azure Load Balancer.

---

## Tahap 8 — Update Kode ke VM & Bersihkan Resource (`terraform destroy`)

* **Jika ada perubahan kode di GitHub branch `cloud/azure-ha-demo`:** tidak perlu buat ulang VM! Cukup jalankan di masing-masing VM:
  ```powershell
  ssh -i "$HOME\.ssh\azure_game_key" -p 2201 azureuser@<LB_IP> "sudo /usr/local/bin/deploy-portal.sh"
  ssh -i "$HOME\.ssh\azure_game_key" -p 2202 azureuser@<LB_IP> "sudo /usr/local/bin/deploy-portal.sh"
  ```

* **Jika demo / presentasi sudah selesai (`Teardown`):**
  ```powershell
  cd "d:\AREAS\3D\game\GamePemadam\Isometric\My project\Assets\Scripts\Database\backend\infra\azure"
  terraform destroy
  ```
  Ketik `yes`. Seluruh VM, Disk, Public IP, Load Balancer, VNet, dan Front Door di `rg-gamepemadam-cloud` akan dihapus bersih, sementara **Supabase Cloud** dan **Azure Blob Storage `gamestorage1` lama tetap aman**.
