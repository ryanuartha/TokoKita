# TokoKita

TokoKita adalah aplikasi belanja Flutter dengan tampilan Material 3. Anda bisa mencari dan melihat detail produk, menyimpan favorit, mengelola keranjang, melakukan checkout, mengatur profil, melacak pesanan, serta menghubungi pusat bantuan.

## Struktur repository

```text
TokoKita/
├── Front-End/   # Aplikasi Flutter
├── Back-End/    # Supabase migrations dan Edge Functions
└── README.md
```

## Fitur

- Supabase Auth untuk sesi akun, pendaftaran, masuk, dan pemulihan kata sandi; nama, telepon, serta foto profil akun disimpan di Supabase.
- Pencarian teks, pencarian foto lokal berdasarkan kemiripan warna, filter kategori/harga/rating/stok, urutan produk, promo, dan produk favorit.
- Berbagi produk melalui tautan publik yang membuka halaman produk di aplikasi, WhatsApp, atau clipboard. Tautan HTTPS saat ini memakai endpoint Supabase; domain dan Android App Links perlu diverifikasi sebelum rilis publik.
- Keranjang, favorit, riwayat dilihat, alamat, profil, dan preferensi tema tersimpan di Supabase per akun. Tamu dapat menjelajah katalog, tetapi harus masuk untuk menyimpan data atau membuat pesanan; data lokal lama hanya diimpor sekali saat login.
- Katalog aktif dibaca dari Supabase untuk pelanggan masuk maupun tamu saat backend dikonfigurasi; gambar produk mendukung aset aplikasi dan URL Storage publik.
- Checkout dengan ongkir Biteship yang divalidasi server, voucher, reservasi stok Supabase, dan pembayaran Midtrans Snap Sandbox.
- Buku alamat Supabase, pemilihan pin alamat di peta jalan OpenStreetMap, serta opsi memakai lokasi perangkat.
- Chat Supabase pelanggan/admin memakai Realtime; tamu harus masuk sebelum membuka chat.
- Banner promo dan voucher checkout dikelola di Supabase; diskon, minimum belanja, masa aktif, dan metode bayar divalidasi server.
- Riwayat pesanan dari server, termasuk ulasan pembelian terverifikasi, rating produk, dan pengajuan retur untuk pesanan selesai.
- Ulasan pembelian terverifikasi dapat memuat maksimal tiga foto produk yang disimpan pada bucket publik dengan aturan unggah terbatas kepada pemilik akun.
- Admin dapat memoderasi ulasan dan menghapus ulasan beserta foto yang tidak pantas.
- Notifikasi push Android memakai Firebase Cloud Messaging; token perangkat terikat ke akun dan dicabut saat logout.
- Operasional admin untuk produk, stok per varian/SKU, kategori, berat produk, banner, kuota voucher, pesanan, chat, pengiriman Biteship Testing, retur, dan refund Midtrans Sandbox yang didukung.
- Dashboard penjual untuk pendapatan, pesanan, retur, refund, stok minimum, dan tren tujuh hari.
- Pengaturan toko, kebijakan privasi, syarat layanan, kebijakan retur, FAQ dinamis, riwayat stok, audit admin, dan ekspor pesanan CSV.
- Permintaan penghapusan akun yang ditinjau admin; akun dengan riwayat pesanan tidak dapat dihapus agar catatan transaksi tetap tersedia.
- Pemantauan error aplikasi yang menyimpan jenis error dan lokasi sumber tanpa mencatat isi pesan atau data pribadi, serta ringkasan peringatan operasional untuk admin.
- Tipografi Plus Jakarta Sans lokal dengan bobot Regular 400, Medium 500, SemiBold 600, dan Bold 700 pada kedua tema.
- Tema terang dan gelap.

## Backend Supabase dan Midtrans

Supabase Auth menangani pendaftaran, masuk, pemulihan kata sandi, dan sesi akun. Checkout membuat `orders` serta `order_items` dalam satu RPC dan menyimpan status awal menunggu pembayaran; stok direservasi untuk mencegah overselling. Edge Function membuat Snap Token Sandbox. Webhook dengan signature valid mengubah status pembayaran, mengesahkan reservasi stok, dan memperbarui jumlah terjual. Status fulfillment aplikasi tetap terpisah (`Belum Bayar`, `Dikemas`, dan seterusnya). Katalog, profil, foto profil, keranjang, favorit, alamat, chat, banner, voucher, riwayat produk, ulasan, notifikasi, dan rating produk tersimpan atau dibaca dari Supabase. Chat memakai tabel `support_conversations` dan `support_messages` yang terdaftar pada Realtime. Foto profil memakai bucket privat per akun; gambar katalog dapat menggunakan bucket publik `product-images`. Riwayat dan keranjang/favorit tamu digabung saat akun pertama kali login. Migration mencatat waktu pesanan selesai agar pengajuan retur dibatasi maksimal tujuh hari.

Ongkir checkout dihitung oleh Edge Function `biteship-rates` dari kode pos gudang, kode pos tujuan, berat produk (gram), dan layanan kurir yang tersedia. Quote tervalidasi memuat metode pickup/drop-off. Setelah pembayaran terkonfirmasi dan admin mengemas pesanan, admin dapat membuat pengiriman memakai Biteship Order API dalam Testing Mode; webhook memperbarui status kurir dan resi. Biteship Testing tidak memicu pickup kurir sungguhan. Stok tersedia dan dipesan per SKU ukuran/warna; `products.stock` hanya merupakan total varian aktif.

Project Supabase yang dikonfigurasi: `rqvsmcxykcmwzepaumzu`. Terapkan seluruh migration dalam urutan nama file melalui Supabase CLI atau SQL Editor. Migration varian terbaru wajib diterapkan sebelum versi aplikasi yang membacanya digunakan. Untuk CLI:

```sh
cd Back-End
supabase login
supabase link --project-ref rqvsmcxykcmwzepaumzu
supabase db push
```

Migration `20261210010000_promotions_recent_views_realtime_admin.sql` membuat tabel `promotions`, `vouchers`, dan `recently_viewed_products`; menambahkan `profiles.role` yang hanya disinkronkan dari `admin_users`; menambahkan RLS admin produk/promosi/voucher; mendaftarkan tabel chat ke Supabase Realtime; dan mengganti validasi voucher checkout agar membaca konfigurasi voucher aktif di database. Migration `20261210013000_restrict_recent_views_rpc.sql` membatasi RPC riwayat produk ke pengguna terautentikasi. Voucher dan banner awal dimasukkan oleh migration. Setelah migration berhasil, jalankan isi `Back-End/supabase/seed.sql` satu kali di SQL Editor untuk memasukkan katalog. Jangan mengulang seed tanpa menghapus katalog terlebih dahulu.

Urutan seluruh migration SQL:

1. `20261209220000_initial_schema.sql` — tabel inti, RLS, dan RPC dasar.
2. `20261209230000_midtrans_snap.sql` — checkout, reservasi stok, dan rekonsiliasi Midtrans.
3. `20261209233000_address_primary_rpc.sql` — pengelolaan alamat utama dan retur.
4. `20261209234000_commerce_sync_operations.sql` — sinkronisasi cart/favorites dan operasi admin.
5. `20261210001200_media_sync_storage.sql` — bucket serta kebijakan gambar/avatar.
6. `20261210002400_order_payment_status.sql` — status pembayaran terpisah dari fulfillment.
7. `20261210010000_promotions_recent_views_realtime_admin.sql` — promosi, voucher, riwayat, role admin, RLS, dan Realtime.
8. `20261210013000_restrict_recent_views_rpc.sql` — membatasi RPC riwayat ke pengguna terautentikasi.
9. `20261210020000_fullstack_notifications_shipping.sql` — notifikasi dan riwayat status pesanan, kategori/berat produk, kode pos alamat, kuota voucher, quote Biteship, read receipts/kartu produk chat, konfirmasi penerimaan, serta RPC checkout dan fulfillment terbaru.
10. `20261210030000_variant_stock_biteship_automation.sql` — stok dan SKU varian, reservasi stok per varian, tabel pengiriman dan event webhook, RPC admin untuk stok/booking, trigger sinkronisasi stok agregat, dan preferensi tema.
11. `20261210032000_seed_media_storage_paths.sql` — memperbarui path gambar produk, banner, serta item pesanan lama ke URL publik Supabase Storage.
12. `20261210034000_biteship_rate_service_permissions.sql` — memberi Edge Function hak minimal service-role untuk membaca produk/varian dan menyimpan quote ongkir.
13. `20261210035000_order_item_variant_insert_trigger.sql` — mengisi dan memvalidasi SKU aktif sebelum item pesanan dimasukkan, termasuk insert dari RPC checkout yang lebih lama.
14. `20261210036000_public_reviews_read_access.sql` — memberikan hak baca kolom publik ulasan yang dipakai katalog kepada role `anon`, mengikuti policy RLS yang memang sudah mengizinkan ulasan dibaca publik.
15. `20261211000000_single_vendor_operations.sql` — pengaturan toko, FAQ, audit admin, riwayat stok, permintaan penghapusan akun, dan metrik dashboard single-vendor.
16. `20261212000000_product_links_review_images_monitoring.sql` — tautan produk publik, foto ulasan, dan log error aplikasi.
17. `20261213000000_review_moderation_push_tokens.sql` — moderasi ulasan oleh admin dan penyimpanan token push per akun.

Migration ulasan tersebut sudah diterapkan melalui SQL Editor. Karena penerapan
manual tidak tercatat dalam riwayat migration CLI, `supabase db push` dapat
menampilkannya sebagai pending; perintah grant ini idempoten.

Atur `MIDTRANS_SERVER_KEY` Sandbox sebagai Edge Function secret di Supabase Dashboard (Project Settings → Edge Functions → Secrets). Nilai harus berawalan `SB-Mid-server-`; function menolak key live dan hanya memakai host Sandbox Midtrans. Jangan menaruh Server Key, `service_role`, atau secret key di aplikasi, file `.env` yang di-commit, maupun source control. Deploy Edge Functions:

```sh
cd Back-End
supabase functions deploy create-snap-transaction
supabase functions deploy sync-midtrans-status
supabase functions deploy cancel-snap-transaction
supabase functions deploy midtrans-notification
supabase functions deploy refund-approved-return
supabase functions deploy biteship-rates
supabase functions deploy biteship-create-shipment
supabase functions deploy biteship-webhook
supabase functions deploy process-account-deletion
supabase functions deploy product-share
supabase functions deploy send-push-notification
```

Atur Payment Notification URL di dashboard Midtrans Sandbox ke:
`https://rqvsmcxykcmwzepaumzu.supabase.co/functions/v1/midtrans-notification`

Untuk konfirmasi email membuka aplikasi Android, tambahkan redirect URL berikut ke Supabase Dashboard → Authentication → URL Configuration → Redirect URLs:
`id.tokokita.app://auth-callback`

Atur `BITESHIP_API_KEY` dari **Biteship Testing Mode** dan pastikan nilainya berawalan `biteship_test.`. Function booking menolak API key live. Isi juga Edge Function secrets berikut dengan detail pickup gudang yang sesuai:

- `BITESHIP_ORIGIN_POSTAL_CODE` — kode pos gudang 5 digit; samakan dengan asal yang digunakan untuk tarif.
- `BITESHIP_ORIGIN_CONTACT_NAME`, `BITESHIP_ORIGIN_PHONE`, `BITESHIP_ORIGIN_ADDRESS`.
- `BITESHIP_WEBHOOK_SECRET` — nilai acak kuat untuk mengautentikasi webhook.
- `BITESHIP_COURIERS` opsional untuk membatasi kurir yang diminta.

Tambahkan webhook pada dashboard Biteship **Testing Mode** untuk event `order.status`, `order.price`, dan `order.waybill_id`, dengan alamat:
`https://rqvsmcxykcmwzepaumzu.supabase.co/functions/v1/biteship-webhook`

Atur signature key/header `x-tokokita-biteship-secret` dan secret yang sama dengan `BITESHIP_WEBHOOK_SECRET`. Aktifkan retry webhook (disarankan 3 kali). Endpoint menerima ping verifikasi berbadan kosong dari Biteship. Jangan gunakan API key atau webhook live.

Variabel yang perlu disiapkan:

- Aplikasi Flutter: `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`.
- Supabase Edge Function secret: `MIDTRANS_SERVER_KEY` dari akun Midtrans **Sandbox**. Midtrans client key tidak digunakan oleh aplikasi ini.
- Supabase Edge Function secrets Biteship Testing: `BITESHIP_API_KEY`, `BITESHIP_ORIGIN_POSTAL_CODE`, `BITESHIP_ORIGIN_CONTACT_NAME`, `BITESHIP_ORIGIN_PHONE`, `BITESHIP_ORIGIN_ADDRESS`, dan `BITESHIP_WEBHOOK_SECRET`; `BITESHIP_COURIERS` opsional.
- `SUPABASE_URL`, `SUPABASE_ANON_KEY`, dan `SUPABASE_SERVICE_ROLE_KEY` untuk Edge Functions disediakan otomatis oleh Supabase; jangan menyalin service-role key ke aplikasi.

Pembayaran GoPay/QRIS dan kartu dibuka melalui Snap Sandbox. Aplikasi tidak menandai pembayaran berhasil berdasarkan tombol pengguna: status diperbarui hanya setelah sinkronisasi status Midtrans atau webhook dengan signature valid. COD dicatat di Supabase tetapi penagihan tetap manual. Setelah admin mengemas pesanan, tombol pengiriman membuat booking Biteship Testing secara idempoten; status dan nomor resi disinkronkan lewat webhook.

Setelah akun admin terdaftar dan diverifikasi di Supabase Auth, berikan akses hanya kepada akun yang ditunjuk dengan menambahkan UUID-nya ke `public.admin_users` melalui SQL Editor. Trigger akan menyinkronkan `profiles.role`; pengguna tidak dapat mengubah kolom role tersebut. Pemeriksaan akses tetap memakai `is_app_admin()`/`admin_users` dan RLS. Jangan memberi peran admin kepada seluruh pengguna. Panel kelola produk/banner/voucher tersedia dari inbox chat maupun operasional penjual.

## Data lokal dan batas simulasi

Tamu hanya dapat membaca katalog/promo; keranjang, favorit, riwayat dilihat, alamat, chat, notifikasi akun, dan pesanan memerlukan sesi Supabase. Saat login, versi aplikasi dapat mengimpor data keranjang/favorit/riwayat/alamat lokal lama sekali, lalu menyimpannya ke Supabase. Tampilan tema tersimpan di `profiles.theme_mode`. Pencarian foto membandingkan warna gambar di perangkat, bukan mengenali objek dengan AI. Gambar seed produk/banner telah diunggah ke bucket publik `product-images`; logo/asset untuk fixture offline masih menjadi bundle aplikasi. Admin juga dapat memakai URL Storage. Produk dapat dibagikan melalui endpoint publik Supabase dan custom scheme Android.

**Batas integrasi yang masih tersisa:** Modul demo lokal (`OrderStore`, `LocalChatStore`, dan data katalog fallback) masih ada untuk fixture/offline test, tetapi entry point menolak membuka aplikasi belanja tanpa konfigurasi Supabase dan jalur guest pada konfigurasi online tidak memakai penyimpanan bisnis lokal. Daftar metode bayar masih berupa konten UI statis. Tautan produk menggunakan endpoint HTTPS Supabase dan custom scheme Android; domain publik serta Digital Asset Links masih diperlukan untuk membuka aplikasi dari browser secara konsisten pada semua perangkat. Notifikasi push latar belakang memerlukan konfigurasi Firebase/FCM dan file layanan platform yang tidak boleh disimpan ke source control.

## Backup dan pemantauan operasional

- Aktifkan backup harian Supabase dan simpan minimal 7 hari backup; gunakan Point-in-Time Recovery untuk produksi jika tersedia.
- Uji restore database ke proyek terpisah sebelum rilis produksi.
- Pantau penggunaan database, Storage, Edge Functions, kegagalan webhook, dan batas kuota Supabase.
- Periksa ringkasan peringatan operasional pada dashboard admin. Log error hanya memuat sumber dan tipe error, bukan pesan atau data pribadi.
- Simpan secret Midtrans, Biteship, Firebase, dan Supabase hanya di secret manager. Jangan menyimpan service-account key atau credential layanan pada aplikasi atau repository.
- Konfigurasi Android Firebase disimpan lokal pada `Front-End/android/app/google-services.json` dan dikecualikan dari Git.
- Set secret `FIREBASE_SERVICE_ACCOUNT_JSON` dengan JSON service account Firebase melalui Supabase CLI atau Dashboard. Jangan mencetak atau mengirim isi JSON ke chat atau repository.
- Untuk push notification, siapkan Firebase project, Android `google-services.json`, FCM server credential melalui secret manager, dan daftar token perangkat yang terikat ke akun. Gunakan token hanya untuk notifikasi yang disetujui pengguna.

Fixture offline/test masih memiliki ongkir simulasi Rp10.000 per pesanan; fixture tersebut bukan alur transaksi yang dapat dibuka dari entry point aplikasi. Untuk checkout online, tarif berasal dari quote Biteship; voucher bebas ongkir yang aktif dapat menghapus ongkir dan diskon lain dibatasi agar tidak melebihi subtotal. Klaim cashback, cicilan, Buy 1 Get 1, dan hadiah fisik tidak termasuk implementasi.

Stok transaksi dikelola di Supabase: stok dicadangkan saat order dibuat, dilepas bila pembayaran ditolak/kedaluwarsa/dibatalkan, dan dikonsumsi saat pesanan dibayar atau COD dikonfirmasi. Midtrans Sandbox tidak memindahkan dana nyata. Refund penuh dapat diminta admin untuk metode pembayaran yang didukung Midtrans; metode pembayaran lain dan COD memerlukan pengembalian manual di luar aplikasi, lalu statusnya ditandai selesai oleh admin.

Mode demo lokal di dalam beberapa widget hanya dipakai oleh test/offline fixture; `main()` tidak membuka aplikasi belanja tanpa Supabase publishable key. Midtrans tetap pada Sandbox (key `SB-Mid-server-` wajib) dan Biteship wajib memakai Testing Mode (`biteship_test.` wajib); Edge Functions menolak key live. Biteship Testing tidak memesan pickup kurir sungguhan. Checkout memerlukan akun Supabase dan alamat penerima dengan kode pos yang valid; guest checkout belum tersedia.

## Menjalankan

Persyaratan: Flutter SDK yang memenuhi versi di `Front-End/pubspec.yaml` dan Android SDK untuk menjalankan aplikasi Android.

Salin template konfigurasi lokal dan isi dengan URL serta publishable key
Supabase. File konfigurasi lokal sudah dikecualikan oleh `.gitignore`.

```powershell
Copy-Item Front-End/config/local.example.json Front-End/config/local.json
```

Jalankan dari folder `Front-End`:

```sh
cd Front-End
flutter pub get
flutter run --dart-define-from-file=config/local.json
```

## Pemeriksaan

```sh
cd Front-End
flutter analyze
flutter test
```

## Build Android

```sh
cd Front-End
flutter build appbundle --release --dart-define-from-file=config/local.json
```

File AAB dibuat di `Front-End/build/app/outputs/bundle/release/app-release.aab`. Build ini memakai konfigurasi signing debug untuk pengujian lokal. Siapkan upload key sebelum distribusi ke Google Play.

## Struktur

- `Front-End/lib/data`: integrasi Supabase dan penyimpanan domain
- `Front-End/lib/models`: model data
- `Front-End/lib/screens`: layar aplikasi
- `Front-End/lib/theme`: warna, tipografi, dan tema
- `Front-End/lib/widgets`: komponen antarmuka bersama
- `Front-End/assets`: gambar dan font
- `Back-End/supabase/migrations`: skema dan kebijakan backend
- `Back-End/supabase/functions`: Edge Functions pembayaran dan pengiriman
- `Front-End/test`: pengujian widget dan fitur
