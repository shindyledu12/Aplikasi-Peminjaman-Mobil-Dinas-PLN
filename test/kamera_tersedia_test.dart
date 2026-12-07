// Pengujian deteksi kamera di `lib/utils/lingkungan.dart`.
//
// Pilihan "Ambil Foto" hanya ditampilkan kalau perangkat mendukung kamera.
// Di desktop — termasuk browser Chrome di Windows/macOS/Linux, tempat
// `image_picker` menerjemahkan kamera menjadi `<input capture>` yang
// diabaikan dan akhirnya membuka dialog berkas biasa — pilihan itu harus
// hilang dan diganti keterangan. Di HP (aplikasi maupun browser) kamera
// tetap harus tersedia.

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_plnmobile/utils/lingkungan.dart';

void main() {
  group('kameraTersedia', () {
    test('HP: kamera tersedia', () {
      expect(kameraTersedia(platform: TargetPlatform.android), isTrue);
      expect(kameraTersedia(platform: TargetPlatform.iOS), isTrue);
      expect(kameraTersedia(platform: TargetPlatform.fuchsia), isTrue);
    });

    test('desktop: kamera tidak tersedia', () {
      expect(kameraTersedia(platform: TargetPlatform.windows), isFalse);
      expect(kameraTersedia(platform: TargetPlatform.macOS), isFalse);
      expect(kameraTersedia(platform: TargetPlatform.linux), isFalse);
    });

    test('tanpa platform eksplisit memakai platform yang sedang berjalan', () {
      // defaultTargetPlatform selalu android di dalam test, jadi kamera
      // dianggap tersedia dan pilihan "Ambil Foto" tetap muncul di test.
      expect(defaultTargetPlatform, TargetPlatform.android);
      expect(kameraTersedia(), isTrue);
    });
  });
}
