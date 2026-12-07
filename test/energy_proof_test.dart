// Pengujian bukti pengisian pada riwayat energi (BBM / listrik):
//
// 1. URL bukti dari field `foto` ikut terbaca oleh layanan riwayat.
// 2. Kartu "Informasi Pengisian" menampilkan tombol lihat foto.
// 3. Pengisian tanpa foto menyatakan "Belum ada foto" — bukan tombol mati.
// 4. Foto dibuka pada dialog yang bisa diperbesar dan ditutup.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:flutter_application_plnmobile/models/history_models.dart';
import 'package:flutter_application_plnmobile/services/api_client.dart';
import 'package:flutter_application_plnmobile/services/api_history_service.dart';
import 'package:flutter_application_plnmobile/widgets/energy_history_card.dart';

/// URL bukti persis seperti dikirim `riwayat.php`.
const String urlBukti =
    'http://localhost/flutterpln_api/uploads/bukti_20261012_abc123.png';

/// Kartu riwayat BBM; [foto] diisi kalau skenarionya butuh bukti.
EnergyHistory kartu({String foto = ''}) => EnergyHistory(
  type: HistoryEnergyType.bbm,
  name: 'PERTAMAX',
  date: '07 Oct 2026 - 11.20 WIB',
  amount: '10',
  unit: 'L',
  pricePerUnit: 'Rp 15.520',
  totalCost: 'Rp 155.200',
  distanceKm: '0 km',
  foto: foto,
);

/// Membuat service riwayat dengan jawaban HTTP berisi satu transaksi
/// energi dari `baris`, lalu membacanya lewat [ApiHistoryService].
Future<DataResult<List<EnergyHistory>>> bacaRiwayat(
  Map<String, Object?> baris,
) async {
  final klien = MockClient((request) async {
    expect(request.url.path, endsWith('/riwayat.php'));

    return http.Response(
      jsonEncode({
        'success': true,
        'data': [
          {
            'id': 'TRX001',
            'name': 'PERTAMAX',
            'date': '07 Oct 2026 - 11.20 WIB',
            'amount': '10',
            'unit': 'L',
            'pricePerUnit': 'Rp 15.520',
            'totalCost': 'Rp 155.200',
            'distanceKm': '0 km',
            'location': '-',
            ...baris,
          },
        ],
      }),
      200,
      headers: {'content-type': 'application/json'},
    );
  });

  return ApiHistoryService(
    client: ApiClient(client: klien),
  ).loadEnergy(type: HistoryEnergyType.bbm);
}

void main() {
  group('bukti ikut terbaca dari riwayat', () {
    test('field foto berisi URL bukti unggahan', () async {
      final hasil = await bacaRiwayat({'foto': urlBukti});

      expect(hasil.data!.single.foto, urlBukti);
    });

    test('pengisian tanpa foto berarti string kosong', () async {
      final hasil = await bacaRiwayat({'foto': ''});

      expect(hasil.data!.single.foto, '');
    });

    test('pengisian lama tanpa field foto tetap aman', () async {
      final hasil = await bacaRiwayat(const {});

      expect(hasil.data!.single.foto, '');
    });
  });

  group('kartu riwayat energi', () {
    testWidgets('kartu dengan bukti menampilkan tombol lihat foto', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EnergyHistoryCard(record: kartu(foto: urlBukti)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Bukti Pengisian'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Lihat foto'), findsOneWidget);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Lihat foto'));
      await tester.pumpAndSettle();

      expect(find.byType(Image), findsOneWidget, reason: 'foto dibuka penuh');
      expect(find.byTooltip('Tutup'), findsOneWidget);
    });

    testWidgets('kartu tanpa bukti menyatakan belum ada foto', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: EnergyHistoryCard(record: kartu())),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Bukti Pengisian'), findsOneWidget);
      expect(find.text('Belum ada foto'), findsOneWidget);
      expect(find.text('Lihat foto'), findsNothing);
    });
  });
}
