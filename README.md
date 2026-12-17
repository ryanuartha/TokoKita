# TokoKita

TokoKita adalah aplikasi belanja satu toko yang dibuat dengan Flutter. Pembeli dapat melihat katalog, menyimpan produk, mengelola alamat, dan memantau pesanan. Data akun dan aplikasi menggunakan Firebase; pembayaran dan ongkir masih berupa simulasi di dalam aplikasi.

## Menjalankan aplikasi

Siapkan Flutter SDK 3.47 atau yang lebih baru, Android SDK, serta proyek Firebase. Di Firebase Console:

1. Tambahkan aplikasi Android dengan ID `id.tokokita.app`.
2. Unduh `google-services.json` dan letakkan di `android/app/google-services.json`.
3. Aktifkan Email/Password di Authentication.
4. Buat database Cloud Firestore dan aktifkan Cloud Storage.
5. Siapkan Firebase CLI, pilih proyek, lalu terapkan aturan akses dari repository.

File konfigurasi Firebase lokal tidak disimpan di Git. Jangan mengunggah file konfigurasi privat atau kredensial server.

```powershell
flutter pub get
flutter run
```

Untuk menerapkan aturan Firestore dan Storage:

```powershell
firebase login
firebase use --add
firebase deploy --only firestore:rules,storage
```

Dokumen admin harus dibuat oleh pemilik proyek di `admins/{uid}` dengan `active: true`. Jangan memberi hak admin dari aplikasi klien. Saat admin pertama kali memuat katalog yang masih kosong, aplikasi akan mengisi produk contoh dari data lokal proyek. Data backend lama tidak dipindahkan.

## Memeriksa dan membuat build

```powershell
flutter analyze
flutter test
flutter build apk --release
```

APK hasil build berada di `build/app/outputs/flutter-apk/TokoKita.apk`. Build saat ini ditujukan untuk pengujian langsung; siapkan signing key sendiri sebelum menerbitkan aplikasi.
