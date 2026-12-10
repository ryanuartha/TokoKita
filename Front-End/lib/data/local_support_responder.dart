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
      return 'Untuk demo, pembayaran hanya simulasi lokal. Tidak ada uang yang diproses. Pilih metode di Keranjang lalu lanjutkan ke halaman konfirmasi.';
    }
    if (normalized.contains('kirim') ||
        normalized.contains('resi') ||
        normalized.contains('lacak')) {
      return 'Pelacakan demo tersedia di Profil > Riwayat Pesanan. Status dan resi simulasi dimajukan manual; belum terhubung ke kurir.';
    }
    if (normalized.contains('retur') ||
        normalized.contains('refund') ||
        normalized.contains('kembali')) {
      return 'Pengajuan retur demo tersedia pada rincian pesanan selesai hingga 7 hari. Persetujuan dan refund hanya simulasi lokal.';
    }
    if (normalized.contains('stok') ||
        normalized.contains('tersedia') ||
        normalized.contains('produk')) {
      return 'Stok dan katalog saat ini merupakan data demo di perangkat. Periksa halaman produk untuk melihat pilihan dan stok simulasi.';
    }

    return 'Terima kasih sudah menghubungi TokoKita. Ini balasan otomatis demo; pesan tersimpan di perangkat dan belum diteruskan ke petugas. Anda dapat bertanya tentang produk, pembayaran, pengiriman, atau retur.';
  }
}
