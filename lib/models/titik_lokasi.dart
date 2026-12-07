/// Koordinat satu titik di permukaan bumi, dipakai pemilih lokasi.
class TitikLokasi {
  const TitikLokasi({required this.lat, required this.lng});

  /// Tampilan awal peta sebelum user memilih titik (Semarang sekitar
  /// kantor), supaya kolom peta langsung menunjukkan wilayah yang wajar.
  static const TitikLokasi lokasiAwal = TitikLokasi(
    lat: -6.9932,
    lng: 110.4168,
  );

  /// Lintang.
  final double lat;

  /// Bujur.
  final double lng;

  /// Teks "-7.607912, 110.443123".
  ///
  /// Dipakai sebagai alamat cadangan kalau geocoding tidak bisa diakses,
  /// sekaligus penanda bahwa kolom alamat sedang berisi koordinat.
  @override
  String toString() => '${_angka(lat)}, ${_angka(lng)}';

  static String _angka(double nilai) => nilai.toStringAsFixed(6);

  /// Dua titik sama kalau koordinatnya sama.
  ///
  /// Dibutuhkan supaya peta bisa membedakan "titik ini hasil ketikan user"
  /// dengan "titik ini datang dari luar" hanya lewat perbandingan nilai.
  @override
  bool operator ==(Object lain) =>
      lain is TitikLokasi && lain.lat == lat && lain.lng == lng;

  @override
  int get hashCode => Object.hash(lat, lng);

  /// Membaca teks alamat yang isinya koordinat, misalnya hasil pilihan di
  /// peta yang belum berhasil diterjemahkan jadi nama tempat.
  static TitikLokasi? dariTeks(String teks) {
    final List<String> bagian = teks.split(',');
    if (bagian.length != 2) {
      return null;
    }

    final double? lat = double.tryParse(bagian[0].trim());
    final double? lng = double.tryParse(bagian[1].trim());

    if (lat == null ||
        lng == null ||
        lat < -90 ||
        lat > 90 ||
        lng < -180 ||
        lng > 180) {
      return null;
    }

    return TitikLokasi(lat: lat, lng: lng);
  }
}
