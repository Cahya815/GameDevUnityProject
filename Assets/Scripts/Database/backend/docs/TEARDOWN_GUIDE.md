# 💰 Panduan Hemat Kredit Azure & Teardown Resource

Dokumen ini berisi langkah praktis agar kredit **Azure for Students ($100)** tidak cepat habis selama pengembangan tugas kuliah, serta cara menghapus resource secara menyeluruh setelah mata kuliah selesai.

---

## 1. Kenapa Tagihan Tetap Berjalan Saat VM Dimatikan dari Terminal?

Perintah `sudo shutdown` atau `sudo poweroff` dari dalam terminal Ubuntu hanya mematikan sistem operasi, **tetapi alokasi compute VM di Azure tetap aktif dan terus menagih biaya per jam**.

✅ **Cara benar menghentikan biaya compute VM:**
1. Buka [Azure Portal](https://portal.azure.com/) ➡️ **Virtual Machines** ➡️ pilih VM kamu (`vm-game1`).
2. Klik tombol **Stop** di menu atas hingga status berubah menjadi **`Stopped (deallocated)`**.

---

## 2. Komponen yang Tetap Dihitung Biaya Meskipun VM Deallocated

Agar tidak kaget melihat saldo berkurang saat VM sedang mati, cek bagian berikut di Azure Portal:

| Komponen | Status Saat VM `Stopped (deallocated)` | Cara Mengecek / Menghemat |
| :--- | :--- | :--- |
| **Compute VM (`Standard_B1s`, dll.)** | ✅ **\$0** (berhenti ditagih) | Pastikan status **Deallocated**, bukan hanya *Stopped*. |
| **Managed OS Disk** | ⚠️ **Tetap ditagih** selama disk masih ada | Gunakan tipe *Standard HDD* / *Standard SSD* ukuran minimal saat buat VM, bukan *Premium SSD*. |
| **Static Public IP** | ⚠️ **Tetap ditagih** per jam selama tidak dilepas | Hapus Public IP jika tidak sedang dipakai jangka panjang, atau hapus Resource Group setelah semester selesai. |
| **Azure Blob Storage (`gamestorage1`)** | 💸 Sangat kecil (sesuai GB data + transaksi) | Tetap bisa dibiarkan aktif untuk development lokal tanpa menyalakan VM. |

---

## 3. Cara Cek Resource Mana yang Memakan Saldo

1. Buka [Azure Portal](https://portal.azure.com/).
2. Masuk ke **Cost Management + Billing** ➡️ **Cost management** ➡️ **Cost analysis**.
3. Ubah filter **Granularity** ke *Daily* dan **Group by** ke *Service name* atau *Resource*.
4. Dari grafik tersebut langsung terlihat resource spesifik mana yang menyumbang biaya terbesar.

---

## 4. Alur Kerja Harian Paling Irit

1. **Development & uji coba:** jalankan backend secara lokal di laptop (`npm run dev` atau Docker lokal). Database Supabase & Azure Blob tetap terhubung langsung dari laptop.
2. **Saat butuh demo / screenshot cloud:** jalankan **Start** VM di Azure Portal ➡️ SSH ➡️ `git pull` & jalankan container Docker ➡️ ambil bukti pengujian.
3. **Setelah selesai demo:** langsung klik **Stop** di Azure Portal hingga status **`Stopped (deallocated)`**.

---

## 5. Teardown Permanen (Setelah Penilaian Akhir Selesai)

Jika seluruh tugas dan proyek akhir sudah dinilai dan VM tidak dibutuhkan lagi:

1. Buka **Resource Groups** di Azure Portal.
2. Pilih Resource Group tempat VM berada.
3. Klik **Delete resource group**, ketik nama resource group untuk konfirmasi, lalu **Delete**.
4. Pastikan **Storage Account (`gamestorage1`)** tidak ikut terhapus sebelum penilaian selesai jika masih dibutuhkan untuk pembuktian Object Storage (atau letakkan Storage Account di Resource Group terpisah jika ingin memusnahkan VM saja).
