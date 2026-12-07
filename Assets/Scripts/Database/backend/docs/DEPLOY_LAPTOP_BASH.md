# ⚡ Panduan Cepat: Terbangkan Terraform dari CLI Laptop (VS Code Git Bash)

Semua kredensial sudah tersimpan aman di [`infra/azure/terraform.tfvars`](../infra/azure/terraform.tfvars) (diabaikan `.gitignore`), jadi kamu **tidak perlu mengetik manual** setiap mau *up* atau *teardown*.

---

## Persiapan Sekali Saja (Jika Baru Install Azure CLI)
Buka terminal **Git Bash** di VS Code (``Ctrl + ` `` ➡️ panah `+` ➡️ **Git Bash**), lalu login sekali:

```bash
az config set core.enable_broker_on_windows=false
az login
```

*(Jika login browser macet di Git Bash, pakai `az login --use-device-code`.)*

---

## 1. Langsung Terbangkan ke Azure (1 Perintah!)
Jalankan dari mana saja di dalam repo (misal `Assets/Scripts` atau folder `backend`):

```bash
bash Database/backend/infra/scripts/azure-local.sh up
```

> **Catatan khusus hari ini:** Kalau sebelumnya kamu sudah sempat `apply` dari Azure Cloud Shell dan RG `rg-gamepemadam-cloud` masih nyala di Azure, tambahkan `--clean` agar skrip otomatis membersihkan RG sisa Cloud Shell sebelum terbang dari laptop:
> ```bash
> bash Database/backend/infra/scripts/azure-local.sh up --clean
> ```

Skrip `up` otomatis mengerjakan semuanya:
1. Mengecek login `az` (kalau expired, langsung memicu login).
2. Membuat SSH key permanen `~/.ssh/azure_game_key` di laptop (jika belum ada) dan otomatis memperbarui `ssh_public_key` di `terraform.tfvars`.
3. Menjalankan `terraform init` & `terraform apply -parallelism=2 -auto-approve`.
4. Menunggu container `portal-app` selesai build, lalu menampilkan link browser **`http://<LB_IP>`**.

---

## 2. Demo Failover (`Tutup VM-1` ➡️ `Pindah ke VM-2`) & Cek Status

```bash
# Cek status Docker di VM-1 & VM-2 + ping /health 6x
bash Database/backend/infra/scripts/azure-local.sh status

# Matikan container VM-1 lalu otomatis uji 4x (pindah ke VM-2)
bash Database/backend/infra/scripts/azure-local.sh stop-vm1

# Nyalakan kembali VM-1 setelah demo selesai
bash Database/backend/infra/scripts/azure-local.sh start-vm1
```

---

## 3. Matikan Semua Resource Setelah Demo (`Teardown`)

```bash
bash Database/backend/infra/scripts/azure-local.sh down
```

*(Semua VM, Public IP, dan Load Balancer di `rg-gamepemadam-cloud` bersih terhapus; `terraform.tfvars`, `gamestorage1`, dan Supabase tetap utuh untuk dipakai lagi besok cukup dengan perintah `up`!)*
