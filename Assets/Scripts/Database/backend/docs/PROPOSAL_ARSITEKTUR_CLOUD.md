# 📑 Proposal Arsitektur Cloud Multi-Layanan: Portal Akun & Telemetri Game Multi-Platform

> **Judul Proyek:** Perancangan Arsitektur Cloud-Native Terdistribusi Berbasis Azure VM, Docker Container, Database Terkelola, dan Object Storage untuk Portal Akun & Telemetri Game Multi-Platform  
> **Studi Kasus:** Game Pemadam — Centralized Player Account Portal & Game Telemetry System  
> **Platform Cloud Utama:** Microsoft Azure (`Azure VM`, `Azure Load Balancer`, `Azure Front Door CDN`, `Azure Blob Storage`, `VNet/NSG`, `Terraform IaC`) & Supabase (`PostgreSQL DBaaS`)  
> **Repositori Kode:** [Cahya815/GameDevUnityProject](https://github.com/Cahya815/GameDevUnityProject) (`Assets/Scripts/Database/backend`)  
> **Alamat Layanan Demo:** `http://70.153.140.180/`  
> **Penyusun:** `245410034` *(Lead)*

---

## 1. Latar Belakang & Studi Kasus Organisasi

### 1.1 Profil Studi Kasus
**Game Pemadam** adalah proyek pengembangan game simulasi pemadam kebakaran berbasis **Unity 3D (Isometric)** yang membutuhkan sistem backend terpusat untuk mengelola akun pemain, keamanan identitas, foto profil (*avatar*), serta pencatatan skor misi dan papan peringkat (*leaderboard*) lintas perangkat.

Dalam implementasinya, kebutuhan sistem melayani dua klien (*multi-platform*):
1. **Unity 3D Game Client (`C#`):** Mengirimkan autentikasi pemain, mencatat hasil penyelesaian misi pemadaman api (`POST /v1/saves`), dan mengambil data peringkat global (`GET /v1/leaderboard/top`).
2. **Web Account Portal (`HTML/JS`):** Antarmuka web mandiri (*Riot-Style Account Portal*) di mana pemain dapat mendaftar, masuk, memperbarui *nickname/Gamer ID*, mengganti kata sandi, dan mengunggah foto profil (*avatar*) langsung dari browser.

### 1.2 Permasalahan yang Diselesaikan
Jika aplikasi dijalankan secara tradisional pada satu server tunggal atau mencampur semua jenis data ke dalam satu database relasional, muncul tiga masalah utama:
1. **Pembengkakan Database:** Menyimpan file biner gambar avatar di dalam tabel PostgreSQL atau sistem file kontainer menyebabkan ukuran database cepat membengkak, memori server terkuras saat menyajikan file statis, dan data berisiko hilang bila kontainer dibangun ulang (*ephemeral container storage*).
2. **Risiko Kebocoran Kredensial di Klien:** Klien game Unity maupun browser web tidak boleh menyimpan *database master key* atau kunci akses storage secara langsung di sisi klien karena mudah dibongkar (*reverse engineering*).
3. **Keterbatasan Akses & Skalabilitas Multi-Platform:** Diperlukan satu API terpusat berbasis HTTP REST & JWT di belakang *Load Balancer* agar aplikasi game desktop/mobile dan portal web berbagi identitas pemain secara konsisten dan tetap tersedia tinggi (*High Availability*).

### 1.3 Solusi Arsitektur yang Diusulkan
Sistem dirancang menggunakan pendekatan **Cloud Multi-Layanan Modular** dalam satu arsitektur terpadu dengan pemisahan tanggung jawab (*Separation of Concerns*):
- **Networking & Load Distribution:** Trafik masuk dari browser dan game client melewati **Azure Load Balancer (`lb-gamepemadam`)** serta dilindungi oleh **Azure Virtual Network (`vnet-gamepemadam`)** dan **Network Security Group (`nsg-gamepemadam`)**.
- **Compute Layer (IaaS + Container Pool):** Backend Node.js/Express dikemas ke dalam **Docker Container (`portal-app`)** di atas pool **Azure Linux Virtual Machine (`vm-game-1` & `vm-game-2`, Ubuntu 24.04 LTS)**.
- **Database Layer (DBaaS):** Data relasional terstruktur (`users`, `game_logs`) dikelola secara terpusat oleh **Supabase Managed PostgreSQL**.
- **Object Storage & Edge Caching:** File gambar biner avatar disimpan di **Microsoft Azure Blob Storage** (`gamestorage1/avatars`) dengan akses baca bertanda tangan (*SAS URL*) yang dipercepat melalui **Azure Front Door CDN (`afd-gamepemadam`)**.
- **Otomasi Infrastruktur (IaC):** Seluruh lapisan jaringan, load balancing, compute, storage, dan CDN didefinisikan secara deklaratif menggunakan **Terraform (`infra/azure/`)**.

---

## 2. Diagram Arsitektur Cloud & Skalabilitas

### 2.1 Arsitektur Cloud Terpadu
Diagram berikut menggambarkan topologi jaringan, *load balancing*, *edge caching*, compute, database, dan penyimpanan objek yang menyusun arsitektur sistem **Game Pemadam**:

```mermaid
flowchart TB
    subgraph Clients["🌐 Klien Multi-Platform (Public Internet)"]
        Web["🖥️ Web Browser Client\n(Riot-Style Account Portal)"]
        Unity["🎮 Unity 3D Game Client\n(EC2Client.cs & AuthManager.cs)"]
    end

    subgraph AzureCloud["☁️ Microsoft Azure Cloud"]
        CDN["⚡ Azure Front Door CDN (afd-gamepemadam)\nEdge Caching Foto Avatar & Terminasi HTTPS"]
        Blob[("📦 Azure Blob Storage (gamestorage1 / avatars)\nObject Storage - Standard_LRS Hot + Read SAS")]

        subgraph VNet["🕸️ Azure Virtual Network (vnet-gamepemadam : 10.0.0.0/16)"]
            LB["⚖️ Azure Load Balancer (lb-gamepemadam : 70.153.140.180)\nDistribusi Port 80 & Health Probe GET /health"]
            NSG["🛡️ Network Security Group (nsg-gamepemadam)\nInbound: Allow 80/443, Restrict SSH 22 | Outbound: 443"]

            subgraph Subnet["Sub-jaringan Aplikasi (subnet-app : 10.0.1.0/24)"]
                VM1["💻 VM 1 (vm-game-1 · Standard_B1s)\nDocker Express (portal-app: 80 → 3000)"]
                VM2["💻 VM 2 (vm-game-2 · Standard_B1s)\nDocker Express (Stateless HA Replica)"]
            end
        end
    end

    subgraph SupabaseCloud["🟢 Supabase Cloud (DBaaS)"]
        PG[("🗄️ Managed PostgreSQL (asxsyvbnuxmhacxbqazb)\n- Tabel users (Akun & avatar_url)\n- Tabel game_logs (Misi & Leaderboard)\n- RLS Enabled (Service Role Backend Only)")]
    end

    Web -->|Avatar HTTPS CDN| CDN
    CDN -.->|Cache Miss Pull + SAS| Blob
    Web -->|HTTP Port 80| LB
    Unity -->|HTTP REST + Bearer JWT| LB
    LB --> NSG --> VM1 & VM2
    VM1 & VM2 -->|HTTPS 443 + Azure SDK Upload| Blob
    VM1 & VM2 -->|HTTPS 443 + Service Role Key| PG
```

### 2.2 Mekanisme Distribusi Beban & CDN Caching
1. **Distribusi Trafik dengan Azure Load Balancer:** Karena API Express bersifat *stateless* (autentikasi memanfaatkan JWT Bearer Token tanpa menyimpan sesi di memori lokal VM), seluruh request dari Web Portal dan Unity Game Client didistribusikan secara merata ke pool instance **VM 1 (`vm-game-1`)** dan **VM 2 (`vm-game-2`)**. *Health probe* `GET /health` memeriksa kesiapan setiap kontainer agar trafik hanya dikirim ke instance yang sehat (*High Availability*).
2. **Akselerasi Aset Avatar dengan Azure Front Door CDN:** File foto profil avatar bersifat *read-heavy* dan jarang berubah. **Azure Front Door CDN (`afd-gamepemadam`)** menempatkan salinan gambar dari origin `gamestorage1.blob.core.windows.net/avatars` ke *edge server* terdekat pemain dengan protokol HTTPS, menurunkan latensi muat gambar sekaligus mengurangi beban pembacaan langsung pada storage origin.

---

## 3. Rincian Layanan Cloud yang Digunakan

Seluruh komponen sistem dipetakan ke lima kategori utama infrastruktur cloud:

| Kategori Layanan | Nama Layanan & Spesifikasi | Sumber Daya / Identitas | Peran dalam Sistem |
| :--- | :--- | :--- | :--- |
| **Compute** | **Azure Virtual Machine** Pool (`Standard_B1s`, 1 vCPU, 1 GiB RAM, Ubuntu 24.04 LTS) + **Docker Engine** (`node:22-alpine`) | VM: `vm-game-1`, `vm-game-2`<br>Container: `portal-app` | Menjalankan server backend Express & Web Portal secara *stateless* dan terisolasi pada port `3000` (dipetakan ke port `80` host VM). |
| **Storage (Object & Block)** | 1. **Azure Blob Storage** (`Standard_LRS`, *Hot Tier*)<br>2. **Azure Managed OS Disk** (`Standard_LRS`, Block Storage) | Storage Account: `gamestorage1`<br>Container: `avatars` | 1. Menyimpan file biner foto avatar (`.jpg`, `.png`, `.webp`, `.gif`, maks 2 MB) terpisah dari database.<br>2. Menyimpan OS Ubuntu dan image Docker pada tiap VM. |
| **Database (DBaaS)** | **Supabase Managed PostgreSQL** | Project ID: `asxsyvbnuxmhacxbqazb` | Menyimpan data terstruktur pada tabel `users` (email, username, `password_hash`, `avatar_url`) dan `game_logs` (skor misi & durasi untuk leaderboard bersama). |
| **IAM (Identity & Access)** | **Azure Storage Shared Key + SAS**, **Supabase Service Role Key**, serta **JWT + Bcrypt** | Backend Middleware (`auth.js`, `azureBlob.js`) | Mengatur otorisasi tingkat layanan (*backend-to-cloud*) dan autentikasi pengguna (`Bearer JWT` 7 hari serta `Read SAS` avatar 1 tahun). |
| **Networking & Edge Delivery** | **Azure Virtual Network (`VNet`)**, **Network Security Group (`NSG`)**, **Azure Standard Load Balancer**, **Static Public IPv4**, & **Azure Front Door CDN** | VNet: `vnet-gamepemadam`<br>NSG: `nsg-gamepemadam`<br>LB: `lb-gamepemadam` (`70.153.140.180`)<br>CDN: `afd-gamepemadam` | Isolasi sub-jaringan VM, filtering firewall port masuk/keluar, *health probe* & distribusi beban multi-VM, serta *edge caching* aset avatar HTTPS. |

---

## 4. Strategi Keamanan & Hak Akses (IAM & Network Security)

Keamanan sistem diterapkan secara berlapis (*Defense in Depth*) pada tiga tingkat:

### 4.1 Keamanan Jaringan (*Azure Network Security Group / Firewall*)
Aturan lalu lintas pada `nsg-gamepemadam` menerapkan prinsip *Least Privilege*:

| Arah | Protokol / Port | Sumber / Tujuan | Kebijakan | Fungsi Keamanan |
| :--- | :--- | :--- | :--- | :--- |
| **Inbound** | TCP `80` (HTTP) & `443` (HTTPS) | `Any` (Internet via Load Balancer) | **Allow** | Melayani akses Web Portal dan REST API dari browser & Unity Client secara terkontrol melalui pintu masuk Load Balancer. |
| **Inbound** | TCP `22` (SSH) | IP Admin (`var.admin_ssh_cidr`) | **Allow (Restricted)** | Membatasi akses *remote shell* hanya dari alamat IP administrator untuk mencegah serangan *brute-force SSH*. |
| **Inbound** | TCP `3000` (Node.js) | Publik | **Deny / Internal Only** | Port internal aplikasi Express hanya diakses melalui *port-forwarding* Docker (`80:3000`) di dalam VM. |
| **Outbound** | TCP `443` (HTTPS) | Supabase & Azure Blob | **Allow** | Mengamankan komunikasi terenkripsi TLS dari server backend menuju database PostgreSQL dan Azure Blob Storage. |

### 4.2 Manajemen Identitas & Rahasia (*IAM & Secret Isolation*)
1. **Isolasi Kunci Admin di Server (`.env`):**
   - Kredensial sensitif (`SUPABASE_SERVICE_ROLE_KEY`, `AZURE_STORAGE_CONNECTION_STRING`, `JWT_SECRET`, `ENCRYPTION_SECRET`) hanya ditempatkan pada lapisan server melalui environment variables dan dikecualikan dari kontrol versi dengan templat terpisah `.env.example`, sehingga kode frontend `index.html` maupun klien C# Unity tidak pernah memegang kunci administrator.
2. **Proteksi Database dengan Row Level Security (RLS):**
   - Tabel `users` dan `game_logs` di Supabase mengaktifkan RLS sehingga akses langsung dari klien anonim diblokir. Hanya backend Express menggunakan `service_role` yang dapat mengeksekusi mutasi data setelah memvalidasi payload dan token.
3. **Kontrol Akses Object Storage (SAS Token & Private Container):**
   - Unggahan file avatar masuk melalui endpoint terproteksi JWT (`POST /v1/profile/avatar`), divalidasi ukuran (maks 2 MB) dan tipe MIME gambar di memori (`multer`), lalu diunggah ke Azure Blob Storage via SDK backend (`BlockBlobClient.uploadData`).
   - Container `avatars` diset pada tingkat akses `private` dan setiap gambar dilayani menggunakan **Shared Access Signature (SAS)** khusus izin baca (`sp=r`) dengan masa berlaku 1 tahun melalui Azure Front Door CDN.

### 4.3 Keamanan Aplikasi & Kontainer
- **Password Hashing:** Kata sandi di-hash satu arah menggunakan `bcryptjs` (10 *salt rounds*) saat registrasi dan diverifikasi ulang saat penggantian kata sandi.
- **Stateless Token Auth:** Rute sensitif (`/auth/me`, `/v1/profile/*`, `POST /v1/saves`) dilindungi middleware `authenticateToken` menggunakan JWT (`HS256`).
- **Non-Root Container User:** `Dockerfile` tahap `production` menjalankan proses Node.js sebagai user non-root (`nodejs`, UID `1001`) untuk membatasi hak akses di dalam kontainer.

---

## 5. Otomasi Infrastruktur (*Infrastructure as Code* — Terraform Azure)

Seluruh topologi jaringan, *load balancer*, pool komputasi VM, penyimpanan objek, dan CDN dideklarasikan sebagai kode (*Infrastructure as Code*) menggunakan **Terraform (`azurerm ~> 4.0`)** pada direktori [`infra/azure/`](../infra/azure/):

- [`infra/azure/main.tf`](../infra/azure/main.tf) — Mendefinisikan `azurerm_resource_group`, `azurerm_virtual_network`, `azurerm_subnet`, `azurerm_network_security_group` (port `80`, `443`, `22`), `azurerm_public_ip`, `azurerm_lb` + `azurerm_lb_probe` (`/health`) + `azurerm_lb_rule`, pool `azurerm_linux_virtual_machine` (`count = 2`, Ubuntu 24.04 LTS + *cloud-init* Docker), `azurerm_storage_account` (`Standard_LRS` Hot) + `azurerm_storage_container` (`avatars`), serta `azurerm_cdn_frontdoor_profile` & routing CDN ke Blob Storage.
- [`infra/azure/variables.tf`](../infra/azure/variables.tf) — Parameterisasi region, jumlah VM (`vm_count`), ukuran VM (`Standard_B1s`), CIDR SSH admin, dan identitas storage account.
- [`infra/azure/outputs.tf`](../infra/azure/outputs.tf) — Output deklaratif berupa IP publik Load Balancer, hostname endpoint Azure Front Door CDN, endpoint Azure Blob Storage, dan nama container avatar.
