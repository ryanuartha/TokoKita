class LocalSupportResponder {
  static String replyTo(String message) {
    final normalized = message.trim().toLowerCase();
    if (normalized.isEmpty) {
      throw ArgumentError.value(
        message,
        'message',
        'Pesan tidak boleh kosong.',
      );
    }

    if (normalized.contains('bayar') ||
        normalized.contains('pembayaran') ||
        normalized.contains('qris')) {
      return 'Pembayaran di mode demo hanya simulasi, tidak ada uang yang ditagihkan. Pilih metode pembayaran di Keranjang untuk melihat langkah berikutnya.';
    }
    if (normalized.contains('kirim') ||
        normalized.contains('resi') ||
        normalized.contains('lacak')) {
      return 'Buka Profil > Riwayat Pesanan untuk melihat pelacakan demo. Status dan nomor resi hanya simulasi; paket tidak dikirim ke kurir.';
    }
    if (normalized.contains('retur') ||
        normalized.contains('refund') ||
        normalized.contains('kembali')) {
      return 'Di mode demo, pengajuan retur tersedia pada rincian pesanan selama 7 hari. Persetujuan dan pengembalian dana hanya simulasi.';
    }
    if (normalized.contains('stok') ||
        normalized.contains('tersedia') ||
        normalized.contains('produk')) {
      return 'Katalog dan stok yang tampil di mode demo hanya contoh. Buka halaman produk untuk melihat pilihan yang tersedia.';
    }

    return 'Pesan ini dijawab otomatis dalam mode demo dan tidak diteruskan ke tim toko. Kamu bisa bertanya tentang produk, pembayaran, pengiriman, atau retur.';
  }
}
