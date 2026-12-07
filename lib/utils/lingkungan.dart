import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// True kalau kode sedang berjalan di dalam widget test.
///
/// Binding Flutter untuk test namanya mengandung "Test" (misalnya
/// `AutomatedTestWidgetsFlutterBinding`), sedangkan binding aplikasi asli
/// namanya `WidgetsFlutterBinding`. Dua hal memakai pengecekan ini:
///
/// * animasi peta, supaya `pumpAndSettle` tidak menunggu animasi berulang
///   tanpa henti;
/// * penyimpanan berkas, karena plugin penyimpanan tidak terpasang saat
///   test dan futures-nya tidak pernah selesai.
///
/// Pengecekan dibungkus `try`: kalau binding belum terbentuk (test biasa
/// yang tidak memakai `testWidgets`), jawabannya ikut `false`.
bool get dalamWidgetTest {
  try {
    return WidgetsBinding.instance.runtimeType.toString().contains('Test');
  } catch (_) {
    return false;
  }
}

/// Apakah kamera bisa dibuka oleh pengambil foto di perangkat ini?
///
/// Pilihan "Ambil Foto" hanya ditampilkan kalau jawabannya `true`.
///
/// Di desktop tidak ada kamera yang bisa dibuka `ImageSource.camera`:
/// `image_picker` menerjemahkannya menjadi elemen HTML
/// `<input type="file" capture="...">`, dan atribut `capture` hanya
/// dipahami browser HP. Browser desktop (Chrome di Windows/macOS/Linux,
/// tempat `defaultTargetPlatform` mengikuti sistem operasi peramban)
/// mengabaikan atribut itu sehingga yang muncul justru dialog pemilih
/// berkas biasa — bukan kamera, persis seperti yang dikeluhkan user.
///
/// Di HP, baik aplikasi asli maupun browser, kamera tetap bisa dipakai,
/// jadi pilihan itu tidak boleh disembunyikan.
///
/// [platform] bisa diisi langsung untuk pengujian; kalau tidak diisi,
/// memakai platform yang sedang berjalan (`defaultTargetPlatform` yang
/// selalu `TargetPlatform.android` di dalam widget test).
bool kameraTersedia({TargetPlatform? platform}) {
  final TargetPlatform p = platform ?? defaultTargetPlatform;

  return p != TargetPlatform.windows &&
      p != TargetPlatform.macOS &&
      p != TargetPlatform.linux;
}
