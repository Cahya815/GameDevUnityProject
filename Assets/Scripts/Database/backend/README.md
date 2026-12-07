# 🔥 Fire Crew — Cloud Backend & Riot-Style Account Portal

Modular Node.js (Express) backend yang melayani **Web Account Portal** (`src/public/index.html`) dan **Unity 3D Game Client** (`Database/*.cs`) dalam satu aplikasi terstruktur.

---

## 🏗️ Arsitektur & Layanan Cloud

| Komponen | Teknologi | Fungsi |
| :--- | :--- | :--- |
| **Compute / API** | Node.js + Express (`Dockerfile`) | REST API & web portal (default port `3000`) |
| **Database (DBaaS)** | Supabase PostgreSQL | Tabel `users` (autentikasi, profil) & `game_logs` (telemetry misi & leaderboard) |
| **Object Storage** | Microsoft Azure Blob Storage | Penyimpanan foto avatar pemain (`AZURE_CONTAINER_NAME`, default `avatars`) + SAS URL |
| **Keamanan** | JWT + Bcrypt (`bcryptjs`) | Autentikasi token stateless & hash password 10 salt rounds |

---

## 📁 Struktur Folder Modular

```text
backend/
├── src/
│   ├── index.js                 # Entry point Express, CORS, static UI, mount routes, /health
│   ├── config.js                # Pembaca & validator environment variables
│   ├── db/
│   │   └── supabase.js          # Query PostgreSQL (users & game_logs)
│   ├── middleware/
│   │   └── auth.js              # Verifikasi JWT Bearer Token
│   ├── routes/
│   │   ├── auth.js              # /auth/* (register, login, me)
│   │   ├── profile.js           # /v1/profile/* (profil, nickname, password, avatar upload/SAS)
│   │   └── game.js              # /v1/saves & /v1/leaderboard/top
│   ├── storage/
│   │   └── azureBlob.js         # Upload Azure Blob & generator SAS Token
│   ├── utils/
│   │   └── encryption.js        # Helper enkripsi AES-256-GCM
│   └── public/
│       └── index.html           # Web Portal (Riot-Style Account UI)
│   ├── docs/
│   │   ├── DEPLOY_AZURE_GUIDE.md                  # Panduan lengkap deploy, demo LB, & failover VM di Azure
│   │   ├── PROPOSAL_ARSITEKTUR_CLOUD.md
│   │   ├── OBJECT_STORAGE_AND_CLOUD_ARCHITECTURE.md
│   │   └── TEARDOWN_GUIDE.md
│   ├── infra/
│   │   ├── azure/                   # Terraform IaC (VNet, NSG, LB + Outbound/SSH NAT, 2x VM Docker, Blob, Front Door)
│   │   │   ├── main.tf
│   │   │   ├── variables.tf
│   │   │   ├── outputs.tf
│   │   │   └── terraform.tfvars.example
│   │   ├── nginx-demo/
│   │   │   └── default.conf         # Nginx L7 round-robin untuk simulasi HA lokal
│   │   └── scripts/
│   │       ├── azure-local.sh       # Runner 1-perintah dari Git Bash laptop (up/status/stop-vm1/start-vm1/down)
│   │       └── deploy-vm.sh         # Skrip Bash standalone sparse-clone branch + Docker deploy di VM
│   ├── Dockerfile
│   ├── docker-compose.yml           # Container dev tunggal (port 3000)
│   ├── docker-compose.ha.yml        # Simulasi multi-VM lokal: Nginx LB (:8080) -> VM-1 & VM-2
│   ├── .env.example
│   └── package.json
```

> **Aturan Menambah Fitur Baru:** Buat file route baru di `src/routes/<fitur>.js`, lalu daftarkan di `src/index.js` dengan `app.use(...)`. Jaga inisialisasi layanan eksternal bersifat non-blocking (`try/catch`) agar fitur lain tidak ikut mati.

---

## 🔌 Daftar Endpoint API

| Method | Endpoint | Auth | Keterangan |
| :--- | :--- | :--- | :--- |
| `GET` | `/health` | Publik | Health check server & konfigurasi storage provider |
| `POST` | `/auth/register` | Publik | Daftar akun baru & terbitkan JWT |
| `POST` | `/auth/login` | Publik | Login email + password & terbitkan JWT |
| `GET` | `/auth/me` | `Bearer JWT` | Ambil info dasar user aktif |
| `GET` | `/v1/profile` | `Bearer JWT` | Ambil profil lengkap + `avatar_url` |
| `PUT` | `/v1/profile/nickname` | `Bearer JWT` | Ubah nickname / gamer ID |
| `PUT` | `/v1/profile/password` | `Bearer JWT` | Ubah password dengan verifikasi password lama |
| `POST` | `/v1/profile/avatar` | `Bearer JWT` | Upload multipart file avatar (`field: avatar`, maks 2 MB) ke Azure Blob |
| `POST` | `/v1/profile/avatar/sas-upload` | `Bearer JWT` | Generate presigned SAS URL untuk direct upload |
| `POST` | `/v1/profile/avatar/confirm` | `Bearer JWT` | Simpan URL avatar hasil direct upload ke database |
| `POST` | `/v1/saves` | `Bearer JWT` | Simpan hasil misi dari Unity Client (`game_logs`) |
| `GET` | `/v1/saves` | Publik | Ambil daftar log misi (query `?limit=`) |
| `GET` | `/v1/leaderboard/top` | Publik | Ambil top leaderboard (query `?limit=`) |

---

## 🚀 Menjalankan Secara Lokal (Hemat Kredit Cloud)

Pengembangan fitur baru cukup dilakukan di laptop — backend lokal tetap terhubung langsung ke **Supabase Cloud** dan **Azure Blob Storage** tanpa perlu menyalakan Azure VM.

```bash
# 1. Masuk ke folder backend
cd "Assets/Scripts/Database/backend"

# 2. Install dependencies
npm install

# 3. Pastikan .env terisi (acuannya .env.example)
# 4. Jalankan server development
npm run dev
```

Buka browser ke `http://localhost:3000/` atau cek `http://localhost:3000/health`.

### Menjalankan dengan Docker

```bash
docker build --target production -t game-portal .
docker run -d --restart always -p 80:3000 --env-file .env --name portal-app game-portal
```

### Simulasi Load Balancer 2-Node Lokal (`VM-1` & `VM-2`)

```bash
docker compose -f docker-compose.ha.yml up --build
```

Buka `http://localhost:8080/` untuk melihat badge `Node: VM-1 / VM-2` dan panel **Monitor Node Load Balancer** di dashboard. Untuk uji failover lokal, jalankan `docker stop game-vm-1`.

---

## 📖 Dokumentasi Terkait
- Panduan 1-Perintah dari Git Bash Laptop: [DEPLOY_LAPTOP_BASH.md](docs/DEPLOY_LAPTOP_BASH.md)
- Panduan Deploy via Azure Cloud Shell: [DEPLOY_AZURE_GUIDE.md](docs/DEPLOY_AZURE_GUIDE.md)
- Arsitektur & Alur Sistem: [OBJECT_STORAGE_AND_CLOUD_ARCHITECTURE.md](docs/OBJECT_STORAGE_AND_CLOUD_ARCHITECTURE.md)
- Panduan Hemat Saldo & Teardown Azure: [TEARDOWN_GUIDE.md](docs/TEARDOWN_GUIDE.md)
- Panduan Docker Detail: [DOCKER.md](DOCKER.md)
