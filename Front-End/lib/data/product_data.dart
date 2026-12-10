import '../models/product.dart';

const List<Product> products = [
  Product(
    id: 'EL-001',
    name: 'Smartphone Nova X Pro 5G',
    category: 'Elektronik',
    imageAsset: 'assets/images/el_001.jpg',
    description: 'Layar AMOLED 120 Hz menampilkan gambar tajam dan halus.',
    detailDescription:
        'Nikmati layar AMOLED 120 Hz untuk bekerja, bermain gim, dan mengambil foto. '
        'Baterainya tahan lama dan mendukung pengisian cepat 67 W untuk menemani aktivitas seharian.',
    price: 3499000,
    originalPrice: 4299000,
    rating: 4.9,
    reviewCount: 328,
    soldCount: 1450,
    badge: 'Terlaris',
  ),
  Product(
    id: 'EL-002',
    name: 'Headphone Studio Wireless',
    category: 'Elektronik',
    imageAsset: 'assets/images/el_002.jpg',
    description: 'Headphone nirkabel over-ear dengan peredam bising aktif.',
    detailDescription:
        'Dengarkan musik atau ikuti rapat dengan lebih nyaman berkat fitur peredam '
        'bising aktif (ANC) dan bantalan telinga yang empuk.',
    price: 899000,
    originalPrice: 1199000,
    rating: 4.8,
    reviewCount: 194,
    soldCount: 820,
    badge: 'Hemat 25%',
  ),
  Product(
    id: 'EL-003',
    name: 'Smartwatch Fit Active GT',
    category: 'Elektronik',
    imageAsset: 'assets/images/el_003.jpg',
    description:
        'Pantau aktivitas, detak jantung, dan kualitas tidur setiap hari.',
    detailDescription:
        'Catat detak jantung, kualitas tidur, dan berbagai aktivitas olahraga. '
        'Desain minimalisnya tahan air hingga kedalaman 50 meter.',
    price: 1299000,
    originalPrice: 1599000,
    rating: 4.7,
    reviewCount: 142,
    soldCount: 650,
    badge: 'Pilihan',
  ),
  Product(
    id: 'EL-004',
    name: 'Speaker Mini Portable Bass+',
    category: 'Elektronik',
    imageAsset: 'assets/images/el_004.jpg',
    description: 'Speaker Bluetooth ringkas dengan suara jernih dan bass kuat.',
    detailDescription:
        'Bawa musik ke mana saja dengan suara stereo dan bass yang mantap. '
        'Baterainya mampu memutar musik hingga 12 jam.',
    price: 450000,
    originalPrice: 550000,
    rating: 4.6,
    reviewCount: 88,
    soldCount: 410,
  ),
  Product(
    id: 'EL-005',
    name: 'Tablet Ultra Pad Pro 11"',
    category: 'Elektronik',
    imageAsset: 'assets/images/el_005.jpg',
    description:
        'Tablet layar 2K untuk bekerja, menggambar, dan menikmati hiburan.',
    detailDescription:
        'Layar 2K yang tajam dan responsif nyaman digunakan untuk menonton film, '
        'menggambar, atau membuka beberapa aplikasi sekaligus.',
    price: 4899000,
    originalPrice: 5999000,
    rating: 4.9,
    reviewCount: 215,
    soldCount: 540,
    badge: 'Unggulan',
  ),
  Product(
    id: 'EL-006',
    name: 'Earbuds True Wireless ANC Pro',
    category: 'Elektronik',
    imageAsset: 'assets/images/el_006.jpg',
    description:
        'Earbuds nirkabel dengan peredam bising aktif dan mikrofon jernih.',
    detailDescription:
        'Nikmati audio tanpa kabel dengan koneksi Bluetooth 5.3 yang stabil. '
        'Mikrofonnya jernih untuk panggilan telepon.',
    price: 599000,
    originalPrice: 799000,
    rating: 4.7,
    reviewCount: 310,
    soldCount: 1890,
    badge: 'Populer',
  ),
  Product(
    id: 'EL-007',
    name: 'Charger GaN USB-C 65W',
    category: 'Elektronik',
    imageAsset: 'assets/images/el_007.jpg',
    description:
        'Adaptor ringkas 65 W untuk mengisi daya perangkat kompatibel.',
    detailDescription:
        'Adaptor GaN dengan port USB-C untuk ponsel, tablet, dan laptop yang mendukung '
        'pengisian daya USB-C. Kecepatan pengisian mengikuti spesifikasi perangkat dan kabel.',
    price: 279000,
    originalPrice: 349000,
    rating: 0,
    reviewCount: 0,
    soldCount: 0,
    initialStock: 24,
    badge: 'Baru',
  ),
  Product(
    id: 'EL-008',
    name: 'Power Bank Slim 20.000 mAh PD',
    category: 'Elektronik',
    imageAsset: 'assets/images/el_008.jpg',
    description:
        'Power bank berkapasitas besar dengan dukungan pengisian USB-C PD.',
    detailDescription:
        'Bawa daya cadangan untuk perjalanan dan aktivitas harian. Kapasitas dan '
        'kecepatan pengisian aktual dapat berbeda sesuai perangkat yang digunakan.',
    price: 399000,
    originalPrice: 499000,
    rating: 0,
    reviewCount: 0,
    soldCount: 0,
    initialStock: 20,
    badge: 'Baru',
  ),
  Product(
    id: 'EL-009',
    name: 'Keyboard dan Mouse Wireless Combo',
    category: 'Elektronik',
    imageAsset: 'assets/images/el_009.jpg',
    description:
        'Paket keyboard dan mouse nirkabel untuk meja kerja yang rapi.',
    detailDescription:
        'Paket perangkat input nirkabel untuk bekerja atau belajar. Periksa jenis '
        'konektor dan kebutuhan baterai sebelum digunakan.',
    price: 299000,
    originalPrice: 379000,
    rating: 0,
    reviewCount: 0,
    soldCount: 0,
    initialStock: 18,
    badge: 'Baru',
  ),
  Product(
    id: 'EL-010',
    name: 'Webcam Full HD 1080p',
    category: 'Elektronik',
    imageAsset: 'assets/images/el_0010.jpg',
    description:
        'Webcam Full HD untuk panggilan video, kelas daring, dan rapat.',
    detailDescription:
        'Kamera USB dengan penutup privasi untuk kebutuhan panggilan video. '
        'Pastikan perangkat dan aplikasi yang digunakan mendukung webcam eksternal.',
    price: 349000,
    originalPrice: 429000,
    rating: 0,
    reviewCount: 0,
    soldCount: 0,
    initialStock: 15,
    badge: 'Baru',
  ),

  Product(
    id: 'PK-001',
    name: 'Hoodie Classic Fleece Premium',
    category: 'Pakaian',
    imageAsset: 'assets/images/pk_001.jpeg',
    description: 'Hoodie fleece lembut dan hangat untuk dipakai sehari-hari.',
    detailDescription:
        'Potongannya santai dan mudah dipadukan. Bahan katun fleece terasa lembut '
        'dan nyaman saat cuaca dingin.',
    price: 249000,
    originalPrice: 320000,
    rating: 4.9,
    reviewCount: 512,
    soldCount: 2300,
    badge: 'Terlaris',
  ),
  Product(
    id: 'PK-002',
    name: 'Kaos Basic Heavyweight Cotton',
    category: 'Pakaian',
    imageAsset: 'assets/images/pk_002.jpg',
    description: 'Kaos katun tebal yang adem dan tidak mudah melar.',
    detailDescription:
        'Kaos berbahan katun combed 24s dengan jahitan rapi dan daya serap keringat yang baik. '
        'Nyaman untuk dipakai sehari-hari.',
    price: 89000,
    originalPrice: 125000,
    rating: 4.8,
    reviewCount: 640,
    soldCount: 3100,
    badge: 'Hemat 28%',
  ),
  Product(
    id: 'PK-003',
    name: 'Jaket Urban Windproof Outer',
    category: 'Pakaian',
    imageAsset: 'assets/images/pk_003.jpg',
    description:
        'Jaket ringan tahan angin untuk menemani aktivitas luar ruangan.',
    detailDescription:
        'Kenakan saat berkendara atau beraktivitas di luar ruangan. Jaket ini memiliki '
        'saku beritsleting dan lapisan dalam yang nyaman.',
    price: 379000,
    originalPrice: 480000,
    rating: 4.9,
    reviewCount: 156,
    soldCount: 780,
    badge: 'Baru',
  ),
  Product(
    id: 'PK-004',
    name: 'Sneakers Daily Comfort Runner',
    category: 'Pakaian',
    imageAsset: 'assets/images/pk_004.jpg',
    description:
        'Sneakers ringan dengan bantalan empuk untuk aktivitas sehari-hari.',
    detailDescription: 'Sol fleksibel dan antiselip membantu langkah terasa nyaman sepanjang hari.',
    price: 499000,
    originalPrice: 650000,
    rating: 4.8,
    reviewCount: 284,
    soldCount: 1290,
    badge: 'Favorit',
  ),
  Product(
    id: 'PK-005',
    name: 'Kemeja Linen Slim Fit Casual',
    category: 'Pakaian',
    imageAsset: 'assets/images/pk_005.jpg',
    description:
        'Kemeja linen yang nyaman untuk acara santai maupun semi-formal.',
    detailDescription:
        'Potongan slim fit memberi tampilan rapi tanpa terasa kaku. Bahan linen terasa '
        'ringan dan nyaman dipakai di cuaca tropis.',
    price: 199000,
    originalPrice: 260000,
    rating: 4.7,
    reviewCount: 188,
    soldCount: 850,
    badge: 'Elegan',
  ),
  Product(
    id: 'PK-006',
    name: 'Celana Chino Stretch Workwear',
    category: 'Pakaian',
    imageAsset: 'assets/images/pk_006.jpg',
    description:
        'Celana chino elastis yang nyaman untuk kerja, kuliah, atau bersantai.',
    detailDescription:
        'Bahan katun twill elastis mengikuti gerak tubuh, cocok untuk aktivitas kerja '
        'maupun waktu santai.',
    price: 229000,
    originalPrice: 299000,
    rating: 4.8,
    reviewCount: 340,
    soldCount: 1620,
    badge: 'Pilihan',
  ),
  Product(
    id: 'PK-007',
    name: 'Celana Jeans Straight Fit',
    category: 'Pakaian',
    imageAsset: 'assets/images/pk_07.jpg',
    description:
        'Celana jeans potongan straight untuk gaya kasual sehari-hari.',
    detailDescription:
        'Potongan straight yang nyaman dan mudah dipadukan dengan berbagai atasan. '
        'Pilih ukuran dan warna sesuai ketersediaan produk.',
    price: 259000,
    originalPrice: 329000,
    rating: 0,
    reviewCount: 0,
    soldCount: 0,
    initialStock: 30,
    badge: 'Baru',
    availableSizes: ['28', '30', '32', '34', '36'],
    availableColors: ['Biru Muda', 'Biru Tua', 'Hitam'],
  ),
  Product(
    id: 'PK-008',
    name: 'Rok Plisket Casual',
    category: 'Pakaian',
    imageAsset: 'assets/images/pk_008.jpg',
    description: 'Rok plisket ringan untuk gaya kasual dan acara santai.',
    detailDescription:
        'Lipatan plisket memberi tampilan rapi dan mudah dipadukan dengan atasan '
        'favorit. Pilih ukuran dan warna sesuai ketersediaan produk.',
    price: 149000,
    originalPrice: 189000,
    rating: 0,
    reviewCount: 0,
    soldCount: 0,
    initialStock: 22,
    badge: 'Baru',
    availableSizes: ['S', 'M', 'L', 'XL'],
    availableColors: ['Hitam', 'Mocca', 'Dusty Pink'],
  ),
  Product(
    id: 'PK-009',
    name: 'Set Piyama Katun Nyaman',
    category: 'Pakaian',
    imageAsset: 'assets/images/pk_009.jpg',
    description: 'Set atasan dan celana piyama untuk waktu istirahat di rumah.',
    detailDescription:
        'Set piyama dengan atasan dan celana panjang untuk digunakan saat bersantai '
        'atau beristirahat. Pilih ukuran dan warna yang tersedia.',
    price: 219000,
    originalPrice: 279000,
    rating: 0,
    reviewCount: 0,
    soldCount: 0,
    initialStock: 20,
    badge: 'Baru',
    availableSizes: ['S', 'M', 'L', 'XL'],
    availableColors: ['Navy', 'Abu-abu', 'Sage'],
  ),
  Product(
    id: 'PK-010',
    name: 'Polo Shirt Cotton Pique',
    category: 'Pakaian',
    imageAsset: 'assets/images/pk_0010.jpg',
    description: 'Polo shirt berkerah untuk tampilan kasual yang rapi.',
    detailDescription:
        'Polo shirt dengan bahan pique yang nyaman untuk aktivitas harian. '
        'Pilih ukuran dan warna yang tersedia.',
    price: 169000,
    originalPrice: 219000,
    rating: 0,
    reviewCount: 0,
    soldCount: 0,
    initialStock: 26,
    badge: 'Baru',
    availableSizes: ['S', 'M', 'L', 'XL', 'XXL'],
    availableColors: ['Hitam', 'Putih', 'Navy'],
  ),

  Product(
    id: 'AK-001',
    name: 'Kacamata Polarized Aviator HD',
    category: 'Aksesori',
    imageAsset: 'assets/images/ak_001.jpg',
    description:
        'Kacamata aviator dengan lensa polarized dan perlindungan UV400.',
    detailDescription:
        'Lensa polarized membantu mengurangi silau, sementara perlindungan UV400 menjaga '
        'mata dari paparan sinar matahari. Bingkai logamnya ringan untuk dipakai berkendara.',
    price: 179000,
    originalPrice: 250000,
    rating: 4.9,
    reviewCount: 275,
    soldCount: 1420,
    badge: 'Terlaris',
  ),
  Product(
    id: 'AK-002',
    name: 'Ransel Laptop Waterproof 20L',
    category: 'Aksesori',
    imageAsset: 'assets/images/ak_002.jpg',
    description:
        'Ransel tahan percikan air dengan kompartemen laptop hingga 15,6 inci.',
    detailDescription:
        'Bahan nilon tahan percikan air dan bantalan punggung yang nyaman untuk dibawa bepergian. '
        'Tersedia port USB serta beberapa kantong penyimpanan.',
    price: 329000,
    originalPrice: 420000,
    rating: 4.8,
    reviewCount: 480,
    soldCount: 2350,
    badge: 'Andalan',
  ),
  Product(
    id: 'AK-003',
    name: 'Dompet Kulit Genuine Bifold',
    category: 'Aksesori',
    imageAsset: 'assets/images/ak_003.jpeg',
    description:
        'Dompet bifold kulit asli dengan slot kartu dan perlindungan RFID.',
    detailDescription:
        'Dompet kulit bifold dengan tekstur alami dan slot kartu yang tertata. '
        'Lapisan RFID membantu melindungi kartu dari pemindaian tanpa izin.',
    price: 159000,
    originalPrice: 210000,
    rating: 4.9,
    reviewCount: 390,
    soldCount: 1980,
    badge: 'Kulit',
  ),
  Product(
    id: 'AK-004',
    name: 'Jam Tangan Analog Minimalis',
    category: 'Aksesori',
    imageAsset: 'assets/images/ak_004.jpg',
    description: 'Jam tangan analog bergaya klasik dengan tali kulit.',
    detailDescription:
        'Tampil sederhana dengan mesin quartz yang akurat dan ketahanan air. '
        'Tali kulitnya melengkapi gaya kasual maupun formal.',
    price: 489000,
    originalPrice: 650000,
    rating: 4.8,
    reviewCount: 160,
    soldCount: 740,
    badge: 'Elegan',
  ),
  Product(
    id: 'AK-005',
    name: 'Topi Baseball Canvas Vintage',
    category: 'Aksesori',
    imageAsset: 'assets/images/ak_005.jpg',
    description:
        'Topi baseball kanvas dengan lingkar kepala yang bisa disesuaikan.',
    detailDescription:
        'Bahan kanvasnya nyaman dipakai dan membantu melindungi wajah dari sinar matahari. '
        'Bordir sederhana membuatnya mudah dipadukan dengan pakaian kasual.',
    price: 69000,
    originalPrice: 99000,
    rating: 4.7,
    reviewCount: 530,
    soldCount: 2890,
    badge: 'Hemat 30%',
  ),
  Product(
    id: 'AK-006',
    name: 'Botol Minum Stainless Thermal',
    category: 'Aksesori',
    imageAsset: 'assets/images/ak_006.jpg',
    description: 'Tumbler stainless steel yang menjaga minuman panas atau dingin hingga 12 jam.',
    detailDescription:
        'Terbuat dari stainless steel SUS 304 antikarat dengan lapisan vakum ganda '
        'untuk menjaga suhu minuman lebih lama.',
    price: 139000,
    originalPrice: 189000,
    rating: 4.9,
    reviewCount: 420,
    soldCount: 2600,
    badge: 'Insulasi',
  ),
  Product(
    id: 'AK-007',
    name: 'Kabel Data USB-C Braided Fast Charge',
    category: 'Aksesori',
    imageAsset: 'assets/images/ak_007.jpg',
    description:
        'Kabel USB-C berlapis anyaman untuk pengisian dan transfer data.',
    detailDescription:
        'Kabel USB-C untuk perangkat yang kompatibel. Dukungan pengisian cepat '
        'bergantung pada adaptor dan perangkat yang digunakan.',
    price: 49000,
    originalPrice: 79000,
    rating: 0,
    reviewCount: 0,
    soldCount: 0,
    initialStock: 50,
    badge: 'Baru',
  ),
  Product(
    id: 'AK-008',
    name: 'Tas Selempang Daily Compact',
    category: 'Aksesori',
    imageAsset: 'assets/images/ak_008.jpg',
    description: 'Tas selempang ringkas untuk membawa barang esensial.',
    detailDescription:
        'Kompartemen utama dan saku tambahan membantu menyimpan barang kecil saat '
        'bepergian. Tali dapat disesuaikan untuk kenyamanan pemakaian.',
    price: 189000,
    originalPrice: 239000,
    rating: 0,
    reviewCount: 0,
    soldCount: 0,
    initialStock: 16,
    badge: 'Baru',
    availableColors: ['Hitam', 'Navy', 'Cokelat'],
  ),
  Product(
    id: 'AK-009',
    name: 'Travel Organizer Pouch Set',
    category: 'Aksesori',
    imageAsset: 'assets/images/ak_009.jpg',
    description: 'Set pouch untuk merapikan perlengkapan saat bepergian.',
    detailDescription:
        'Beberapa pouch dengan ukuran berbeda untuk memisahkan pakaian dan '
        'perlengkapan perjalanan di dalam tas atau koper.',
    price: 99000,
    originalPrice: 139000,
    rating: 0,
    reviewCount: 0,
    soldCount: 0,
    initialStock: 28,
    badge: 'Baru',
    availableColors: ['Hitam', 'Abu-abu', 'Navy'],
  ),
  Product(
    id: 'AK-010',
    name: 'Payung Lipat Otomatis Anti-UV',
    category: 'Aksesori',
    imageAsset: 'assets/images/ak_0010.jpg',
    description:
        'Payung lipat dengan mekanisme buka-tutup otomatis untuk perjalanan.',
    detailDescription:
        'Payung ringkas yang mudah disimpan di tas. Gunakan tombol pada gagang '
        'untuk membuka atau menutup payung sesuai petunjuk pemakaian.',
    price: 129000,
    originalPrice: 169000,
    rating: 0,
    reviewCount: 0,
    soldCount: 0,
    initialStock: 24,
    badge: 'Baru',
    availableColors: ['Hitam', 'Navy', 'Maroon'],
  ),
];

const List<String> productCategories = [
  'Semua',
  'Elektronik',
  'Pakaian',
  'Aksesori',
];
