# Play Store listing — Lembar

Teks listing (judul, deskripsi singkat, deskripsi lengkap, catatan rilis) untuk 6 bahasa ada di
`fastlane/metadata/android/<locale>/`. Teks itu bisa disalin ke Play Console, atau di-upload dengan
`fastlane supply --skip_upload_apk --skip_upload_aab`.

| Locale Play Console | Folder | Judul |
|---|---|---|
| English (United States) – default | `en-US` | Lembar: EPUB & PDF Reader |
| Indonesian | `id` | Lembar: Pembaca EPUB & PDF |
| Spanish (Spain) | `es-ES` | Lembar: lector de EPUB y PDF |
| Chinese (Simplified) | `zh-CN` | Lembar：EPUB 与 PDF 阅读器 |
| Korean | `ko-KR` | Lembar: EPUB·PDF 리더 |
| Russian | `ru-RU` | Lembar: читалка EPUB и PDF |

Batas Play: judul ≤ 30, deskripsi singkat ≤ 80, deskripsi lengkap ≤ 4000, catatan rilis ≤ 500 karakter.
Semua file di atas sudah di bawah batas. Kalau mengubah teks, cek ulang panjangnya.

Untuk pasar Spanyol Amerika Latin, salin `es-ES` ke `es-419`.

---

## Sebelum upload pertama

- **Package name masih `com.example.epub_ink_reader`.** Play menolak package `com.example.*`.
  Ganti `applicationId` dan `namespace` di `android/app/build.gradle.kts` sebelum upload pertama.
  Package name **tidak bisa diubah** setelah app terbit.
- **Kebijakan privasi** (`PRIVACY_POLICY.md`) harus di-host di URL publik, lalu URL-nya diisi di
  Play Console (App content → Privacy policy).
- **Email kontak developer** wajib diisi di Store settings.

## Detail di Play Console

- **Kategori:** Books & Reference
- **Tag yang relevan:** Ebook reader, PDF reader, Books
- **Iklan:** Tidak ada iklan (App content → Ads → No).
- **Pembelian dalam aplikasi:** Tidak ada.
- **Target audiens:** 13+ atau 18+. Jangan pilih kategori anak, karena app membuka file apa pun yang dipilih pengguna.
- **Content rating (kuesioner IARC):** App pembaca. Tidak ada konten bawaan, chat, atau pembelian.
  Pengguna hanya membuka file milik sendiri.
- **Akses semua file (All files access):** Tidak perlu deklarasi. Izin `MANAGE_EXTERNAL_STORAGE`
  sudah dihapus; app memakai pemilih file sistem (Storage Access Framework).

## Data safety (App content → Data safety)

- **Apakah app mengumpulkan atau membagikan data pengguna?** Tidak.
  - Semua data (daftar buku, progres, bookmark, highlight, catatan, rak, pengaturan) hanya
    disimpan di perangkat dan tidak pernah dikirim ke luar.
  - Izin `INTERNET` hanya dipakai server lokal di perangkat (loopback) untuk menampilkan EPUB.
    Tidak ada koneksi ke server eksternal.
  - Fitur Bacakan mengirim teks halaman ke mesin text-to-speech sistem milik pengguna. Data itu
    tidak dikumpulkan oleh app, jadi tidak perlu dideklarasikan sebagai pengumpulan data. Hal ini
    sudah dijelaskan di kebijakan privasi.
- **Enkripsi saat transit:** Tidak relevan (tidak ada data yang dikirim).
- **Permintaan penghapusan data:** Pengguna menghapus data lewat Clear data atau uninstall.

## Aset grafis yang perlu disiapkan

- Ikon app 512 × 512 px (PNG 32-bit). Ikon launcher sekarang masih ikon default Flutter.
- Feature graphic 1024 × 500 px.
- Screenshot ponsel: minimal 2 (disarankan 4–8). Usulan isi: library dengan sampul dan rak,
  halaman EPUB tema kertas, highlight dengan catatan, pengaturan "Aa", dan PDF.
- Screenshot tablet 7" dan 10": disarankan, karena layout tablet dan foldable sudah didukung.
- Simpan screenshot di `fastlane/metadata/android/<locale>/images/phoneScreenshots/` kalau
  memakai fastlane.
