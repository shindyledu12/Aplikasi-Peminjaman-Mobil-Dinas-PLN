/// Format angka rupiah untuk ditampilkan di aplikasi.
///
/// Pemisah ribuan memakai titik, mengikuti penulisan lazim di Indonesia:
/// `1487500` menjadi `1.487.500`.
///
/// Angka negatif tetap memakai tanda minus di depan, bukan tanda kurung,
/// supaya mudah dibaca di daftar dan ringkasan.
String formatRupiah(num nilai) {
  final bool negatif = nilai < 0;
  final String digits = nilai.abs().round().toString();

  final StringBuffer buffer = StringBuffer();
  for (int i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) {
      buffer.write('.');
    }
    buffer.write(digits[i]);
  }

  return '${negatif ? '-' : ''}${buffer.toString()}';
}

/// Format rupiah lengkap dengan awalan "Rp ".
///
/// Nilai negatif ditulis `Rp -1.500` supaya tanda minusnya tidak hilang di
/// belakang awalan.
String formatRupiahRp(num nilai) => 'Rp ${formatRupiah(nilai)}';
