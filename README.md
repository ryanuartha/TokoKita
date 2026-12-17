# TokoKita

TokoKita adalah aplikasi belanja satu toko yang dibuat dengan Flutter. Pembeli dapat melihat katalog, menyimpan produk, mengelola alamat, dan memantau pesanan. Data akun dan aplikasi menggunakan Firebase; pembayaran dan ongkir masih berupa simulasi di dalam aplikasi.

## Menjalankan aplikasi

Siapkan Flutter SDK 3.47 atau yang lebih baru, Android SDK, serta proyek Firebase. Di Firebase Console, buat proyek lalu:

1. Tambahkan aplikasi Android dengan ID `id.tokokita.app`.
2. Aktifkan penyedia Email/Password di Authentication.
3. Buat database Cloud Firestore. Pilih lokasi yang dekat dengan pengguna; lokasi database tidak dapat diubah setelah dibuat.
4. Aktifkan Cloud Storage.

Konfigurasikan FlutterFire untuk Android dari root proyek:

```powershell
npm install -g firebase-tools
firebase login
dart pub global activate flutterfire_cli
dart pub global run flutterfire_cli:flutterfire configure --project=PROJECT_ID --platforms=android
```

Perintah tersebut menghasilkan `lib/firebase_options.dart` dan `android/app/google-services.json`. Opsi Firebase di `lib/firebase_options.dart` adalah konfigurasi klien yang dipakai aplikasi dan disimpan di Git. File `google-services.json` tetap lokal dan diabaikan Git. Jangan pernah mengunggah kredensial server atau service-account key.

Setelah konfigurasi tersedia:

```powershell
flutter pub get
flutter run
```

Untuk menerapkan aturan Firestore dan Storage:

```powershell
firebase deploy --project=PROJECT_ID --only firestore:rules,storage
```

Dokumen admin harus dibuat oleh pemilik proyek di `admins/{uid}` dengan `active: true`. Jangan memberi hak admin dari aplikasi klien. Saat admin pertama kali memuat katalog yang masih kosong, aplikasi akan mengisi produk contoh dari data lokal proyek. Data backend lama tidak dipindahkan.

## Memeriksa dan membuat build

```powershell
flutter analyze
flutter test
flutter build apk --release
```

APK hasil build berada di `build/app/outputs/flutter-apk/TokoKita.apk`. Build saat ini ditujukan untuk pengujian langsung; siapkan signing key sendiri sebelum menerbitkan aplikasi.
