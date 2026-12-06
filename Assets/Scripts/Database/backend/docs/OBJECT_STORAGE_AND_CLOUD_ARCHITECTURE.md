# 🏛️ Laporan Teknis: Penyimpanan File Gambar Menggunakan Azure Blob Storage pada Portal Akun Game

> **Mata Kuliah:** Teknologi Cloud Computing & Praktikum Komputasi Awan  
> **Institusi:** Universitas Teknologi Digital Indonesia (UTDI)  
> **Layanan Cloud:** Microsoft Azure (Azure Virtual Machine & Azure Blob Storage) & Supabase PostgreSQL  
> **Alamat Web Aktif:** `http://70.153.140.180/` (Bisa langsung dibuka di browser)  
> **Studi Kasus:** Web Portal Manajemen Akun Pemain (*Gaya Riot Games / Steam*)  

---

## 📑 DAFTAR ISI
1. [Tujuan & Ringkasan Sistem](#1-tujuan--ringkasan-sistem)
2. [Konsep Dasar Penyimpanan Cloud di Azure](#2-konsep-dasar-penyimpanan-cloud-di-azure)
   - 2.1 Perbedaan 3 Jenis Penyimpanan (Block, File, dan Object Storage)
   - 2.2 Karakteristik Azure Blob Storage
   - 2.3 Kenapa File Gambar Harus Dipisah dari Database?
3. [Alur Kerja Sistem (2 Diagram Alur)](#3-alur-kerja-sistem-2-diagram-alur)
   - 3.1 Alur 1: Login dan Register Akun (Data Teks)
   - 3.2 Alur 2: Upload File ke Object Storage (File Gambar)
   - 3.3 Tampilan Antarmuka Web Portal Akun
4. [Penyimpanan Data & Endpoint Upload File](#4-penyimpanan-data--endpoint-upload-file)
   - 4.1 Tabel Database: Hanya Menyimpan Link Foto
   - 4.2 Endpoint Utama: Upload Foto Profil (`POST /v1/profile/avatar`)
5. [Daftar Komponen & Server Cloud yang Aktif](#5-daftar-komponen--server-cloud-yang-aktif)
6. [Cara Pengujian Sistem di Browser](#6-cara-pengujian-sistem-di-browser)
7. [Cara Mematikan Server Agar Saldo $100 Tetap Hemat](#7-cara-mematikan-server-agar-saldo-100-tetap-hemat)

---

## 1. Tujuan & Ringkasan Sistem

Pada sistem game modern (seperti *Valorant, Mobile Legends, atau Steam*), pemain tidak perlu membuka game hanya untuk mengganti foto profil atau memperbarui password. Semuanya dilakukan melalui halaman web khusus yang disebut **Centralized Account Portal**.

### Apa Saja yang Berjalan di Proyek Ini?
1. **Server Aplikasi:** Berjalan di dalam kontainer Docker pada **Azure Virtual Machine (Ubuntu)** dengan alamat IP publik `70.153.140.180`.
2. **Web Portal Akun:** Halaman web ringan tempat pemain bisa mendaftar akun, login, mengganti nama (nickname), dan mengunggah foto profil.
3. **Penyimpanan yang Terpisah:**
   * **Data Akun (Teks):** Disimpan di database Supabase PostgreSQL (email, username, dan password yang diacak).
   * **File Foto (Biner):** Disimpan langsung di **Microsoft Azure Blob Storage** (`gamestorage1` / folder `avatars`).

---

## 2. Konsep Dasar Penyimpanan Cloud di Azure

### 2.1 Perbedaan 3 Jenis Penyimpanan (Block, File, dan Object Storage)

Di dunia cloud computing, ada 3 jenis penyimpanan dengan fungsi yang berbeda:

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                 3 JENIS PENYIMPANAN DI MICROSOFT AZURE                      │
├─────────────────────┬─────────────────────────────┬─────────────────────────┤
│   BLOCK STORAGE     │        FILE STORAGE         │     OBJECT STORAGE      │
│(Azure Managed Disks)│        (Azure Files)        │   (Azure Blob Storage)  │
├─────────────────────┼─────────────────────────────┼─────────────────────────┤
│• Berfungsi seperti  │• Berfungsi seperti folder   │• Tempat khusus menyimpan│
│  harddisk internal  │  bersama (sharing folder)   │  file biner (foto, lagu,│
│  komputer / laptop  │• Bisa diakses ramai-ramai   │  video, backup)         │
│• Dipakai untuk OS   │  lewat jaringan lokal kantor│• Setiap file punya link │
│  Linux & sistem file│• Kurang cocok untuk file    │  URL web sendiri        │
│  utama server VM    │  foto publik game           │• Biaya per GB termurah  │
└─────────────────────┴─────────────────────────────┴─────────────────────────┘
```

| Perbandingan | Block Storage (Disk VM) | File Storage (Azure Files) | Object Storage (Azure Blob) |
| :--- | :--- | :--- | :--- |
| **Bentuk Data** | Blok harddisk fisik (raw) | Struktur folder bertingkat | File utuh + metadata kustom |
| **Cara Akses** | Lewat sistem operasi server | Protokol jaringan kantor (SMB/NFS) | Lewat internet (HTTP/HTTPS) |
| **Contoh Penggunaan** | Drive OS Linux pada Azure VM | Folder dokumen kantor | **Foto Avatar Pemain Game** |

---

### 2.2 Karakteristik Azure Blob Storage

1. **Satu File, Satu Link:** Setiap foto yang diunggah memiliki alamat URL unik di internet (contoh: `https://gamestorage1.blob.core.windows.net/avatars/namafile.png`).
2. **File Tidak Bisa Rusak di Jalan (ETag):** Azure otomatis menghitung sidik jari data (*hash ETag*) untuk memastikan file gambar yang sampai tidak rusak atau terpotong.
3. **Skalabilitas Tanpa Batas:** Kita tidak perlu memikirkan sisa kapasitas harddisk server; Azure Blob bisa menampung ribuan foto secara otomatis.

---

### 2.3 Kenapa File Gambar Harus Dipisah dari Database?

Pada aplikasi web biasa, pemula sering membuat kesalahan dengan menyimpan file gambar langsung di dalam database (format base64) atau di harddisk server aplikasi.
* **Akibatnya:** Database menjadi sangat besar dan berat, memori RAM server cepat habis, dan loading web menjadi lambat.

#### Solusi yang Benar:
1. File fisik gambar disimpan di **Azure Blob Storage**.
2. Database hanya bertugas menyimpan **link teks** URL foto tersebut.
3. Saat pemain membuka profil di browser, gambar langsung ditarik dari server Azure, bukan membebani database utama.

---

## 3. Alur Kerja Sistem (2 Diagram Alur)

Untuk memudahkan pemahaman saat presentasi, alur sistem dibagi menjadi dua bagian: **Alur Akun** dan **Alur Upload Foto**.

---

### 3.1 Alur 1: Login dan Register Akun (Data Teks)

#### 🔹 Versi Sederhana: Alur Cepat Akun
Diagram ini memperlihatkan interaksi sederhana antara pemain, server Express, dan database akun:

```mermaid
flowchart LR
    Pemain["🎮 Pemain di Browser\n(Buka Web Portal)"]
    Server["📦 Server Backend (Docker)\nCek & Amankan Data"]
    DB[("🗄️ Database Supabase\nSimpan Akun Pemain")]

    Pemain -->|1. Isi Email & Password| Server
    Server -->|2. Acak Password & Simpan| DB
    DB -->|3. Data Berhasil Disimpan| Server
    Server -->|4. Berikan Tiket Masuk (JWT Token)| Pemain
```

---

#### 🔸 Versi Lengkap: Pengecekan Akun & Token Keamanan
Diagram ini menjelaskan bagaimana password diamankan dan bagaimana halaman web tahu bahwa pemain sudah login:

```mermaid
flowchart TD
    Client["🌐 Pemain / Browser Web\n(http://70.153.140.180/)"]
    
    subgraph HostVM ["☁️ Azure Linux VM (Ubuntu)"]
        subgraph DockerContainer ["📦 Kontainer Docker (Port 80)"]
            Router["🔐 Pengatur Rute Akun\n(/auth & /v1/profile)"]
            Satpam["🛡️ Pengecek Tiket (JWT)\nMemastikan Pemain Berhak Akses"]
            Pengacak["🔑 Pengacak Password (Bcrypt)\nPassword Tidak Disimpan Mentah"]
        end
    end

    subgraph DatabaseCloud ["🗄️ Database Supabase"]
        TabelUser[("📋 Tabel users\n- id\n- email\n- username\n- password_acak\n- link_avatar")]
    end

    %% Pendaftaran & Masuk
    Client -->|1. Daftar: Kirim Email & Password| Router
    Router -->|2. Password Diacak Jadi Kode Rahasia| Pengacak
    Pengacak -->|3. Simpan Data Akun Baru| TabelUser

    Client -->|4. Login: Masukkan Password| Router
    Router -->|5. Cek Kesesuaian Password Acak| TabelUser
    Router -->|6. Jika Cocok, Terbitkan Tiket Masuk (JWT)| Client

    %% Ganti Nama
    Client -->|7. Ubah Nickname (Bawa Tiket JWT)| Satpam
    Satpam -->|8. Tiket Valid| Router
    Router -->|9. Perbarui Nama Baru di Database| TabelUser
```

---

### 3.2 Alur 2: Upload File ke Object Storage (File Gambar)

#### 🔹 Versi Sederhana: Upload Foto ke Azure Blob
Diagram ini menunjukkan bagaimana file foto fisik masuk ke Azure Blob, sementara database hanya mencatat linknya saja:

```mermaid
flowchart LR
    Pemain["🖼️ Pemain Pilih Foto"]
    Server["📦 Server Backend\nTerima File Sementara"]
    AzureBlob[("☁️ Azure Blob Storage\nSimpan File Fisik Gambar")]
    Database[("🗄️ Database Supabase\nSimpan Link Foto Saja")]

    Pemain -->|1. Upload File Gambar| Server
    Server -->|2. Teruskan File Asli ke Azure| AzureBlob
    AzureBlob -->|3. Terbitkan Link Akses Gambar| Server
    Server -->|4. Simpan Link Foto ke Database| Database
    Server -->|5. Tampilkan Foto di Web| Pemain
```

---

#### 🔸 Versi Lengkap: Dari Pilih File Sampai Foto Tampil di Layar
Diagram ini menjelaskan urutan langkah teknis dari saat pemain menekan tombol simpan foto:

```mermaid
flowchart TD
    Client["🌐 Halaman Web Pemain\n(Pilih File Foto Profil)"]
    
    subgraph AzureHost ["☁️ Server Azure VM (70.153.140.180)"]
        subgraph DockerBackend ["📦 Kontainer Backend Express"]
            PenerimaFile["📥 Penerima Upload (Multer)\nMenampung File di Memori Sementara"]
            KonektorAzure["⚡ Penghubung Azure SDK\nMengirim Data Biner Gambar"]
            PembuatKarcis["🎫 Pembuat Izin Akses (SAS)\nMenerbitkan Link Akses Aman"]
        end
    end

    subgraph AzureStorageCloud ["🗃️ Microsoft Azure Blob Storage"]
        AkunStorage["🏢 Akun Storage: gamestorage1"]
        WadahFoto["📁 Folder Khusus: avatars\n(Tempat Menyimpan Foto Asli)"]
        AkunStorage --> WadahFoto
    end

    subgraph DatabaseCloud ["🗄️ Database Supabase"]
        CatatanURL[("📋 users.avatar_url\n(Mencatat Link Foto)")]
    end

    %% Urutan Eksekusi
    Client -->|1. Pilih Foto (.png / .jpg)| Client
    Client -->|2. Kirim File Foto ke Server Backend| PenerimaFile
    PenerimaFile -->|3. Teruskan Aliran File ke Azure| KonektorAzure
    KonektorAzure -->|4. Simpan File Fisik ke Wadah Azure| WadahFoto
    WadahFoto -->|5. File Berhasil Tersimpan (Kode 201)| KonektorAzure
    
    KonektorAzure -->|6. Buat Link Foto Resmi (Izin Akses 1 Tahun)| PembuatKarcis
    PembuatKarcis -->|7. Link URL Foto Jadi| PenerimaFile
    
    PenerimaFile -->|8. Simpan Link URL ke Database| CatatanURL
    PenerimaFile -->|9. Kirim Respon Sukses ke Web| Client
    Client -.->|10. Browser Langsung Tampilkan Gambar dari Azure| WadahFoto
```

#### 💡 Kenapa Alur Ini Sangat Mudah & Anti-Gagal?
1. **Tidak Diblokir Browser (Bebas Masalah CORS):** Karena file dikirim ke server web di alamat yang sama (`70.153.140.180`), browser tidak akan pernah memblokir proses upload.
2. **Foto Langsung Bisa Dilihat Siapa Saja:** Link foto yang dihasilkan Azure sudah dibekali izin akses resmi (selama 1 tahun), jadi foto profil pemain akan selalu muncul di perangkat mana saja tanpa error akses ditolak.
3. **Database Tetap Ringan:** Database hanya mencatat sebaris teks URL, tidak menyimpan data gambar yang berat.

---

### 3.3 Tampilan Antarmuka Web Portal Akun

Berikut adalah rancangan halaman web yang tampil di browser (`http://70.153.140.180/`):

```text
┌──────────────────────────────────────────────────────────────────────────────────┐
│  🔥 FIRE CREW / RIOT-STYLE ACCOUNT PORTAL                [ KomandanRendy ] [LOGOUT] │
├──────────────────────────────────────────────────────────────────────────────────┤
│  NAVIGASI TAB:   [ 👤 RIOT ID / PROFIL ]    [ 🔒 KEAMANAN AKUN (PASSWORD) ]      │
├──────────────────────────────────────────────────────────────────────────────────┤
│                                                                                  │
│  [ TAB 1: RIOT ID & FOTO PROFIL ]                                                │
│                                                                                  │
│   ┌───────────────┐   FOTO PROFIL PEMAIN                                         │
│   │               │   Format: JPG, PNG, WebP (Maks. 2MB)                         │
│   │   [ AVATAR ]  │   Penyimpanan: Microsoft Azure Blob Storage                  │
│   │               │                                                              │
│   └───────────────┘   [ 📁 PILIH FOTO BARU ]  [ ⬆️ SIMPAN KE AZURE BLOB ]         │
│                                                                                  │
│   ─────────────────────────────────────────────────────────────────────────────  │
│                                                                                  │
│   NICKNAME / GAMER ID                                                            │
│   Nama tampilan pemain yang terlihat di seluruh sistem game.                     │
│   [ KomandanRendy          ]  [ SIMPAN PERUBAHAN NICKNAME ]                      │
│                                                                                  │
│ ─────────────────────────────────────────────────────────────────────────────────│
│  [ TAB 2: KEAMANAN AKUN ]                                                        │
│                                                                                  │
│   UBAH KATA SANDI                                                                │
│   Kata Sandi Saat Ini : [ ********** ]                                           │
│   Kata Sandi Baru     : [ ********** ] (Min. 8 karakter)                         │
│   Konfirmasi Sandi    : [ ********** ]                                           │
│   [ 🔐 PERBARUI KATA SANDI ]                                                     │
│                                                                                  │
│   INFORMASI AKUN                                                                 │
│   Email Terdaftar     : rendy@damkar.id                                          │
│   Terdaftar Sejak     : 28 Oktober 2026                                          │
│                                                                                  │
└──────────────────────────────────────────────────────────────────────────────────┘
```

---

## 4. Penyimpanan Data & Endpoint Upload File

### 4.1 Tabel Database: Hanya Menyimpan Link Foto
Struktur tabel database membuktikan bahwa file gambar fisik tidak disimpan di SQL:

```sql
CREATE TABLE public.users (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    email TEXT UNIQUE NOT NULL,
    username TEXT UNIQUE NOT NULL,
    password_hash TEXT NOT NULL,
    avatar_url TEXT DEFAULT NULL, -- Hanya menyimpan teks link foto dari Azure Blob
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW() NOT NULL
);
```

---

### 4.2 Endpoint Utama: Upload Foto Profil (`POST /v1/profile/avatar`)

Karena inti tugas ini adalah **Object Storage**, endpoint utama yang diuji adalah proses upload file biner ke cloud:

* **Alamat Endpoint:** `POST /v1/profile/avatar`
* **Header Wajib:** `Authorization: Bearer <token_jwt>`
* **Format Kirim:** `multipart/form-data` (Nama field: `avatar`)
* **Proses Singkat:** File foto diterima server ➡️ dialirkan ke Azure Blob Storage (`gamestorage1`/`avatars`) ➡️ dibuatkan link akses ➡️ link disimpan ke profil database pemain.
* **Hasil Balasan (Response Sukses 200 OK):**
  ```json
  {
    "success": true,
    "avatar_url": "https://gamestorage1.blob.core.windows.net/avatars/usr_1.jpg?sp=r&st=...&se=...&sig=..."
  }
  ```

> [!NOTE]
> **Kode Sumber Lengkap di GitHub:**  
> Untuk melihat kodingan lengkap backend (fungsi registrasi, login, ganti nama, dan ganti password), semua kode sumber dapat ditinjau langsung di repositori GitHub resmi proyek:  
> 🔗 **GitHub Repository:** [Cahya815/GameDevUnityProject](https://github.com/Cahya815/GameDevUnityProject) (Folder: `Assets/Scripts/Database/backend/src/routes/`)

---

## 5. Daftar Komponen & Server Cloud yang Aktif

Seluruh komponen yang digunakan pada infrastruktur riil:

| Komponen | Layanan Cloud | Nama Sumber Daya | Keterangan / Akses |
| :--- | :--- | :--- | :--- |
| **Komputer Server (VM)** | Azure Virtual Machine | `vm-game1` | Ubuntu Linux (IP Publik: `70.153.140.180`) |
| **Kontainer Aplikasi** | Docker Engine | `portal-app` | Port 80 (Bisa dibuka langsung lewat browser) |
| **Object Storage** | Azure Blob Storage | `gamestorage1` | Folder `avatars` (Tempat simpan foto profil) |
| **Database Akun** | Supabase PostgreSQL | `asxsyvbnuxmhacxbqazb` | Tabel `users` (Menyimpan akun & link foto) |
| **Firewall Jaringan** | Azure Network Security Group | `vm-game1-nsg` | Port 80 (HTTP) terbuka untuk siapa saja |

---

## 6. Cara Pengujian Sistem di Browser

Pengujian dapat dilakukan dengan langkah sederhana berikut:

| Tahap Pengujian | Langkah yang Dilakukan | Hasil yang Diharapkan |
| :--- | :--- | :--- |
| **1. Cek Kondisi Server** | Buka link: `http://70.153.140.180/health` di browser | Muncul tulisan status `ok` dan storage `azure-blob`. |
| **2. Daftar Akun & Login** | Buka `http://70.153.140.180/`, isi form registrasi lalu login | Masuk ke dashboard dan nama pemain muncul di kanan atas. |
| **3. Upload Foto ke Azure** | Klik tombol pilih foto ➡️ Unggah foto avatar baru | Muncul pesan sukses dan foto profil baru langsung berganti. |
| **4. Buka di Perangkat Lain** | Buka alamat `http://70.153.140.180/` lewat HP atau laptop lain | Web portal terbuka lancar dan foto profil tetap tampil sempurna. |

---

## 7. Cara Mematikan Server Agar Saldo $100 Tetap Hemat

Setelah demo atau tugas selesai dinilai oleh dosen, server bisa dimatikan sementara agar saldo gratis $100 Anda tidak berkurang:

1. Buka [Azure Portal](https://portal.azure.com/) dan masuk ke menu **Virtual Machines**.
2. Klik nama server Anda: `vm-game1`.
3. Klik tombol **Stop (Deallocate)** di bagian atas.
4. Status server akan berubah menjadi *Stopped (Deallocated)*. Biaya mesin otomatis menjadi **$0.00**, dan semua data foto maupun akun tetap aman tersimpan.
