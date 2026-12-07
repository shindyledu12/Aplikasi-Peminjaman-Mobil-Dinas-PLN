import 'package:flutter_application_plnmobile/utils/perjalanan_live.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PerjalananLive.jarakTempuh', () {
    test('nol kalau waktu berangkat belum diketahui', () {
      expect(PerjalananLive.jarakTempuh(berangkat: null, jarakRute: 60), 0);
    });

    test('nol kalau perjalanan belum dimulai', () {
      final DateTime berangkat = DateTime(2026, 10, 21, 10);

      expect(
        PerjalananLive.jarakTempuh(
          berangkat: berangkat,
          jarakRute: 60,
          sekarang: berangkat,
        ),
        0,
      );
    });

    test('bertambah mengikuti waktu berjalan', () {
      final DateTime berangkat = DateTime(2026, 10, 21, 10);

      // Satu jam berjalan dengan kecepatan rata-rata 40 km/jam.
      final double jarak = PerjalananLive.jarakTempuh(
        berangkat: berangkat,
        jarakRute: 200,
        sekarang: berangkat.add(const Duration(hours: 1)),
      );

      expect(jarak, closeTo(40, 0.01));
    });

    test('berhenti di panjang rute', () {
      final DateTime berangkat = DateTime(2026, 10, 21, 10);

      // Lima jam berjalan jauh lebih dari rute 60 km.
      final double jarak = PerjalananLive.jarakTempuh(
        berangkat: berangkat,
        jarakRute: 60,
        sekarang: berangkat.add(const Duration(hours: 5)),
      );

      expect(jarak, 60);
    });

    test('berhenti di rute walau rute tidak diketahui', () {
      final DateTime berangkat = DateTime(2026, 10, 21, 10);

      final double jarak = PerjalananLive.jarakTempuh(
        berangkat: berangkat,
        jarakRute: null,
        sekarang: berangkat.add(const Duration(hours: 2)),
      );

      expect(jarak, closeTo(80, 0.01));
    });
  });

  group('PerjalananLive.durasi', () {
    test('kosong kalau waktu berangkat belum diketahui', () {
      expect(PerjalananLive.durasi(berangkat: null), '');
    });

    test('format jam menit detik', () {
      final DateTime berangkat = DateTime(2026, 10, 21, 10);

      expect(
        PerjalananLive.durasi(
          berangkat: berangkat,
          sekarang: berangkat.add(
            const Duration(hours: 1, minutes: 2, seconds: 3),
          ),
        ),
        '01:02:03',
      );
    });

    test('nol kalau jamnya masih negatif', () {
      final DateTime berangkat = DateTime(2026, 10, 21, 10);

      expect(
        PerjalananLive.durasi(
          berangkat: berangkat,
          sekarang: berangkat.subtract(const Duration(minutes: 5)),
        ),
        '00:00:00',
      );
    });
  });

  group('PerjalananLive.waktuServer', () {
    test('membaca tanggal dan jam dari server', () {
      final DateTime? waktu = PerjalananLive.waktuServer(
        '2026-10-21',
        '14:26:57',
      );

      expect(waktu, isNotNull);
      expect(waktu!.year, 2026);
      expect(waktu.month, 10);
      expect(waktu.day, 21);
      expect(waktu.hour, 14);
      expect(waktu.minute, 26);
      expect(waktu.second, 57);
    });

    test('jam kosong berarti tengah malam', () {
      final DateTime? waktu = PerjalananLive.waktuServer('2026-10-21', '');

      expect(waktu, isNotNull);
      expect(waktu!.hour, 0);
    });

    test('null kalau tanggalnya tidak terbaca', () {
      expect(PerjalananLive.waktuServer('', '14:26:57'), isNull);
      expect(PerjalananLive.waktuServer('bukan tanggal', '14:26:57'), isNull);
    });
  });
}
