// Pengujian tab Energi (BBM / listrik) pada Riwayat Kendaraan supaya
// tampilannya mengikuti database:
//
// 1. `vehicleName`/`plateNumber` dari `dt_kendaraan` ikut terbaca; kendaraan
//    yang sudah dihapus memakai kode kendaraan pada transaksinya.
// 2. Kartu BBM menampilkan baris Kendaraan dan Lokasi Pengisian.
// 3. Kartu listrik menampilkan Golongan Tarif dari database — bukan teks
//    "Kendaraan Listrik" yang tetap.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:flutter_application_plnmobile/models/history_models.dart';
import 'package:flutter_application_plnmobile/services/api_client.dart';
import 'package:flutter_application_plnmobile/services/api_history_service.dart';
import 'package:flutter_application_plnmobile/widgets/energy_history_card.dart';

/// Membaca riwayat energi lewat jawaban HTTP palsu yang meniru `riwayat.php`
/// sesudah disesuaikan dengan database (kendaraan dan lokasi ikut terkirim).
Future<DataResult<List<EnergyHistory>>> bacaRiwayat({
  Map<String, Object?> baris = const {},
  HistoryEnergyType type = HistoryEnergyType.bbm,
}) async {
  final klien = MockClient((request) async {
    expect(request.url.path, endsWith('/riwayat.php'));

    return http.Response(
      jsonEncode({
        'success': true,
        'data': [
          {
            'id': 'TRX001',
            'name': 'PERTAMAX',
            'date': '07 Oct 2026 - 04.26 WIB',
            'amount': '10',
            'unit': 'L',
            'pricePerUnit': 'Rp 15.520',
            'totalCost': 'Rp 155.200',
            'distanceKm': '286 km',
            'vehicleName': 'Alva N3',
            'plateNumber': 'B 334 CC',
            'location': 'Bala Desa Gkreeg',
            'foto': '',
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
  ).loadEnergy(type: type);
}

void main() {
  group('kendaraan dan lokasi terbaca dari database', () {
    test('vehicleName dan plateNumber ikut terbaca', () async {
      final hasil = await bacaRiwayat();

      expect(hasil.isSuccess, isTrue, reason: hasil.errorMessage ?? '');
      final record = hasil.data!.single;
      expect(record.vehicle, 'Alva N3');
      expect(record.plate, 'B 334 CC');
      expect(record.location, 'Bala Desa Gkreeg');
    });

    test('kendaraan yang sudah dihapus memakai kode transaksinya', () async {
      final hasil = await bacaRiwayat(
        baris: const {'vehicleName': 'M001', 'plateNumber': '-'},
      );

      final record = hasil.data!.single;
      expect(record.vehicle, 'M001');
      expect(record.plate, '-');
    });

    test('respons lama tanpa kendaraan tetap aman', () async {
      final hasil = await bacaRiwayat(
        baris: const {
          'vehicleName': null,
          'plateNumber': null,
          'location': null,
        },
      );

      final record = hasil.data!.single;
      expect(record.vehicle, '-');
      expect(record.plate, '-');
      expect(record.location, '-');
    });

    test('service mengirim filter ?kd_kendaraan= ke riwayat.php', () async {
      late Uri terkirim;
      final klien = MockClient((request) async {
        terkirim = request.url;

        return http.Response(
          jsonEncode({
            'success': true,
            'data': <Map<String, Object?>>[
              {
                'id': 'TRX001',
                'name': 'PERTAMAX',
                'date': '07 Oct 2026 - 04.26 WIB',
                'amount': '10',
                'unit': 'L',
                'pricePerUnit': 'Rp 15.520',
                'totalCost': 'Rp 155.200',
                'distanceKm': '286 km',
                'vehicleName': 'Alva N3',
                'plateNumber': 'B 334 CC',
                'location': 'Bala Desa Gkreeg',
                'foto': '',
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final hasil = await ApiHistoryService(
        client: ApiClient(client: klien),
        kdKendaraan: 'MT01',
      ).loadEnergy(type: HistoryEnergyType.bbm);

      expect(hasil.isSuccess, isTrue, reason: hasil.errorMessage ?? '');
      expect(terkirim.queryParameters['kd_kendaraan'], 'MT01');
      expect(terkirim.queryParameters['jenis'], 'bbm');
    });
  });

  group('kartu riwayat energi menampilkan data database', () {
    testWidgets('kartu BBM menampilkan kendaraan dan lokasi', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EnergyHistoryCard(
              record: const EnergyHistory(
                type: HistoryEnergyType.bbm,
                name: 'PERTAMAX',
                date: '07 Oct 2026 - 04.26 WIB',
                amount: '10',
                unit: 'L',
                pricePerUnit: 'Rp 15.520',
                totalCost: 'Rp 155.200',
                distanceKm: '286 km',
                vehicle: 'Alva N3',
                plate: 'B 334 CC',
                location: 'Bala Desa Gkreeg',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Jenis BBM'), findsOneWidget);
      expect(find.text('PERTAMAX'), findsOneWidget);
      expect(find.text('Kendaraan'), findsOneWidget);
      expect(find.text('Alva N3 (B 334 CC)'), findsOneWidget);
      expect(find.text('Lokasi Pengisian'), findsOneWidget);
      expect(find.text('Bala Desa Gkreeg'), findsOneWidget);
    });

    testWidgets('kartu listrik menampilkan golongan tarif dan kendaraan', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EnergyHistoryCard(
              record: const EnergyHistory(
                type: HistoryEnergyType.listrik,
                name: 'R1/900',
                date: '13 Oct 2026 - 02.31 WIB',
                amount: '33',
                unit: 'kWh',
                pricePerUnit: 'Rp 1.352',
                totalCost: 'Rp 44.616',
                distanceKm: '-',
                vehicle: 'Alva N3',
                plate: 'B 334 CC',
                location: 'Salaman',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Golongan Tarif'), findsOneWidget);
      expect(find.text('R1/900'), findsOneWidget);
      expect(find.text('Kendaraan Listrik'), findsNothing);
      expect(find.text('Kendaraan'), findsOneWidget);
      expect(find.text('Alva N3 (B 334 CC)'), findsOneWidget);
      expect(find.text('Salaman'), findsOneWidget);
    });

    testWidgets('kendaraan tanpa plat hanya menampilkan nama atau kode', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EnergyHistoryCard(
              record: const EnergyHistory(
                type: HistoryEnergyType.bbm,
                name: 'PERTAMAX',
                date: '07 Oct 2026 - 11.20 WIB',
                amount: '10',
                unit: 'L',
                pricePerUnit: 'Rp 15.520',
                totalCost: 'Rp 155.200',
                distanceKm: '0 km',
                vehicle: 'M001',
                plate: '-',
                location: 'Jl. Ahmad Yani',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('M001'), findsOneWidget);
      expect(find.text('M001 ()'), findsNothing);
    });
  });
}
