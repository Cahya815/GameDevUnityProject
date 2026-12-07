# 🚀 Panduan Deploy & Demo Multi-VM Azure via Bash / Azure Cloud Shell

Panduan **Bash** murni untuk **Azure Cloud Shell (`shell.azure.com`)** / Linux / WSL / Git Bash:
- **Tidak perlu merge ke `main`!** VM maupun Cloud Shell langsung men-clone branch `cloud/azure-ha-demo` dan **hanya mengambil folder `Assets/Scripts/Database/backend`** (tanpa mengunduh aset Unity 3D lain).
- Sudah tersedia skrip standalone [`infra/scripts/deploy-vm.sh`](../infra/scripts/deploy-vm.sh) bila ingin menjalankan/update Docker container secara manual di VM, selain auto-deploy bawaan Terraform.

---

## Tahap 1 — Commit & Push Branch `cloud/azure-ha-demo` dari Laptop

> [!IMPORTANT]
> Perubahan branch `cloud/azure-ha-demo` dibuat di laptop kamu. **Push dulu ke GitHub** sebelum di-clone oleh Azure Cloud Shell dan VM Azure (`vm-game-1` & `vm-game-2`).

Jalankan di **Git Bash** pada laptop kamu:

```bash
cd "/d/AREAS/3D/game/GamePemadam/Isometric/My project"
git status
git add .
git commit -m "feat(cloud): add multi-VM node monitor, HA simulation, and Azure Terraform setup"
git push -u origin cloud/azure-ha-demo
```

> [!CAUTION]
> File `Assets/Scripts/Database/backend/.env` sebelumnya sudah pernah ter-track di branch `main`. Jangan tambah atau commit file `terraform.tfvars` ke GitHub (sudah masuk `.gitignore`).

---

## Tahap 2 — Clone HANYA Folder Backend di Azure Cloud Shell (`~`)

Pindah ke **Azure Cloud Shell (`irvan [ ~ ]$`)**. Karena Cloud Shell berada di server Linux Azure (bukan disk `D:\` laptop), clone **hanya branch `cloud/azure-ha-demo`** dan **hanya folder `Assets/Scripts/Database/backend`**:

```bash
rm -rf ~/backend-repo
git clone --depth 1 --single-branch --branch cloud/azure-ha-demo --filter=blob:none --sparse \
  https://github.com/Cahya815/GameDevUnityProject.git ~/backend-repo
git -C ~/backend-repo sparse-checkout set --cone Assets/Scripts/Database/backend

cd ~/backend-repo/Assets/Scripts/Database/backend/infra/azure
```

Cek cepat: Cloud Shell sudah punya `az` (auto-login) dan `terraform`:

```bash
az account show --query "{name:name, id:id, state:state}" -o table
terraform -version
```

Daftarkan resource provider Azure jika subscription belum pernah memakainya:

```bash
az provider register --namespace Microsoft.Compute
az provider register --namespace Microsoft.Network
az provider register --namespace Microsoft.Storage
az provider register --namespace Microsoft.Cdn
```

---

## Tahap 3 — Siapkan `terraform.tfvars` di Azure Cloud Shell

```bash
cd ~/backend-repo/Assets/Scripts/Database/backend/infra/azure
cp terraform.tfvars.example terraform.tfvars
```

Jika tadi kamu sudah membuat SSH key di Cloud Shell (`~/.ssh/azure_game_key.pub`), tampilkan ulang untuk disalin:

```bash
cat ~/.ssh/azure_game_key.pub
```

Edit `terraform.tfvars` dengan `nano terraform.tfvars`:
1. **`ssh_public_key`**: Tempel baris `ssh-ed25519 AAAA...` dari `cat ~/.ssh/azure_game_key.pub`.
2. **`admin_ssh_cidr`**: Disarankan isi `"*"` sementara saat demo (IP Azure Cloud Shell seperti `135.171.36.90` bisa berubah tiap sesi baru, dan `"*"` memudahkan SSH baik dari Cloud Shell maupun laptop).
3. **`create_storage_account = false`** & **`storage_account_name = "gamestorage1"`**: Mewarisi Storage Account `gamestorage1` yang sudah ada tanpa bentrok nama global dan **aman saat `terraform destroy`**.
4. **`enable_frontdoor_cdn = false`**: Akun **Azure for Students / Free Trial** memblokir resource Azure Front Door (`400 BadRequest`), jadi biarkan `false` agar avatar langsung dilayani lewat Azure Blob HTTPS (`gamestorage1.blob.core.windows.net`).
5. **`location` & `vm_size`**: Jika `Standard_B1s` terkena `SkuNotAvailable` di `Indonesia Central`, cek SKU yang lolos via `az vm list-skus` atau gunakan `"East Asia"` (`location = "East Asia"`).
6. **Isi variabel secret** (`supabase_url`, `supabase_service_role_key`, `azure_storage_connection_string`, `jwt_secret`, `encryption_secret`) dari `.env` milikmu.

---

## Tahap 4 — Terbangkan Infrastruktur di Azure (`terraform apply`)

Masih di `~/backend-repo/Assets/Scripts/Database/backend/infra/azure`:

```bash
terraform init
terraform validate
terraform plan
terraform apply
```

Ketik `yes` saat diminta konfirmasi (proses pembuatan Load Balancer, VNet/NSG, 2x VM, dan Front Door memakan waktu ±3–5 menit).

Ambil IP publik Load Balancer:

```bash
terraform output
LB_IP=$(terraform output -raw load_balancer_public_ip)
echo "Portal URL: http://$LB_IP"
```

> [!NOTE]
> Saat VM pertama kali menyala (`cloud-init`), masing-masing VM otomatis membuat 2 GB swap, memasang Docker, men-clone hanya `Assets/Scripts/Database/backend` dari branch `cloud/azure-ha-demo`, build image Docker, lalu menjalankan `portal-app` sebagai **`VM-1`** dan **`VM-2`**. Tunggu ±2–4 menit setelah `terraform apply` selesai.

Pantau log & status container di tiap VM dari Cloud Shell:

```bash
ssh -i ~/.ssh/azure_game_key -p 2201 azureuser@"$LB_IP" "sudo tail -n 30 /var/log/deploy-portal.log; sudo docker ps"
ssh -i ~/.ssh/azure_game_key -p 2202 azureuser@"$LB_IP" "sudo tail -n 30 /var/log/deploy-portal.log; sudo docker ps"
```

Jika keduanya `Up`, uji lewat Bash:

```bash
curl -i "http://$LB_IP/health"
```

---

## Tahap 5 — Demo Multi-VM & Failover (`Tutup VM-1 -> Pindah ke VM-2`)

### A. Pembuktian Kedua VM Beroperasi
1. Buka `http://<LB_IP>/` di browser laptopmu.
2. Di pojok kanan atas terlihat badge **`Node: VM-1`** atau **`Node: VM-2`**, dan di bawah terdapat panel **Monitor Node Load Balancer (Live Trace)**.
3. Login / Register 2x lalu klik **`⚡ Uji Distribusi (6x Request)`**, atau uji lewat Cloud Shell Bash:
   ```bash
   for i in {1..8}; do curl -sI "http://$LB_IP/health" | grep -i x-handled-by; done
   ```

### B. Pembuktian Failover ("Tutup VM 1 -> Pindah ke VM Lainnya")
1. **Matikan `VM-1`** dari Cloud Shell (atau klik **Stop** di Azure Portal pada `vm-game-1`):
   ```bash
   ssh -i ~/.ssh/azure_game_key -p 2201 azureuser@"$LB_IP" "sudo docker stop portal-app"
   ```
2. Tunggu **±10–15 detik** (health probe `/health` berjalan tiap 5 detik × 2), lalu uji ulang:
   ```bash
   for i in {1..4}; do curl -sI "http://$LB_IP/health" | grep -i x-handled-by; done
   ```
   Semua request (termasuk Login/Profil/Upload di Dashboard Web) otomatis 100% dilayani **`VM-2`**.
3. **Nyalakan kembali `VM-1`:**
   ```bash
   ssh -i ~/.ssh/azure_game_key -p 2201 azureuser@"$LB_IP" "sudo docker start portal-app"
   ```

---

## Tahap 6 — Skrip Clone & Deploy Manual (`infra/scripts/deploy-vm.sh`)

Jika sewaktu-waktu kamu push update ke branch `cloud/azure-ha-demo` (atau membuat VM manual di Azure Portal tanpa Terraform), skrip [`infra/scripts/deploy-vm.sh`](../infra/scripts/deploy-vm.sh) sudah disiapkan untuk meng-clone **hanya folder backend dari branch tersebut**, build Docker, dan menjalankan `portal-app`:

```bash
# Dari repo hasil sparse-clone di dalam VM-1 / VM-2:
sudo SERVER_INSTANCE=VM-1 bash /opt/repo/Assets/Scripts/Database/backend/infra/scripts/deploy-vm.sh
sudo SERVER_INSTANCE=VM-2 bash /opt/repo/Assets/Scripts/Database/backend/infra/scripts/deploy-vm.sh
```

Atau jika menggunakan VM hasil Terraform, cukup jalankan:

```bash
ssh -i ~/.ssh/azure_game_key -p 2201 azureuser@"$LB_IP" "sudo /usr/local/bin/deploy-portal.sh"
ssh -i ~/.ssh/azure_game_key -p 2202 azureuser@"$LB_IP" "sudo /usr/local/bin/deploy-portal.sh"
```

---

## Tahap 7 — Uji dari Unity 3D & Simulasi Lokal + Teardown

* **Unity 3D ([EC2Client.cs](file:///d:/AREAS/3D/game/GamePemadam/Isometric/My%20project/Assets/Scripts/Database/EC2Client.cs)):** Ubah `apiBaseUrl` ke `http://<LB_IP>`, lalu tes Register/Login dan Save Skor.
* **Simulasi Docker Lokal Gratis (di laptop):**
  ```bash
  cd "/d/AREAS/3D/game/GamePemadam/Isometric/My project/Assets/Scripts/Database/backend"
  docker compose -f docker-compose.ha.yml up --build
  # Buka http://localhost:8080/ | Uji stop: docker stop game-vm-1
  ```
* **Hapus seluruh resource demo di Azure Cloud Shell (`Teardown`):**
  ```bash
  cd ~/backend-repo/Assets/Scripts/Database/backend/infra/azure
  terraform destroy
  ```
  `gamestorage1` lama dan Supabase Cloud tetap aman tidak ikut terhapus.
