// Pengujian untuk dua perbaikan terakhir:
//
//  1. Jarak tempuh dihitung otomatis dari titik jemput dan tujuan yang
//     dipilih User, lalu dipakai sebagai panduan di form pengajuan pengisian.
//  2. Preview foto memakai byte berkas, bukan `Image.file`, supaya tidak
//     membuat aplikasi crash di Flutter Web.

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

import 'package:flutter_application_plnmobile/models/titik_lokasi.dart';
import 'package:flutter_application_plnmobile/utils/jarak.dart';
import 'package:flutter_application_plnmobile/widgets/jarak_info.dart';
import 'package:flutter_application_plnmobile/widgets/photo_picker_field.dart';

/// PNG 1x1 yang dipakai sebagai berkas uji.
Uint8List _bytesPng() => base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

void main() {
  group('Perhitungan jarak', () {
    test('satu derajat lintang setara sekitar 111 kilometer', () {
      final double? jarak = Jarak.antara(
        const TitikLokasi(lat: 0, lng: 0),
        const TitikLokasi(lat: 1, lng: 0),
      );

      expect(jarak, isNotNull);
      // Radius bumi yang dipakai rumus haversine menghasilkan 111,19 km
      // untuk satu derajat lintang.
      expect(jarak!, closeTo(111.19, 0.1));
    });

    test('jarak simetris untuk kedua arah', () {
      const TitikLokasi magelang = TitikLokasi(lat: -7.2225, lng: 110.4147);
      const TitikLokasi yogyakarta = TitikLokasi(lat: -7.7956, lng: 110.3695);

      final double? a = Jarak.antara(magelang, yogyakarta);
      final double? b = Jarak.antara(yogyakarta, magelang);

      expect(a, isNotNull);
      expect(a, b);
      // Jarak lurus Magelang ke Yogyakarta sekitar 64 km.
      expect(a!, closeTo(63.9, 1.0));
    });

    test('titik yang sama berarti jarak nol', () {
      const TitikLokasi titik = TitikLokasi(lat: -7.2225, lng: 110.4147);

      expect(Jarak.antara(titik, titik), 0);
    });

    test('titik yang belum dipilih menghasilkan null', () {
      const TitikLokasi titik = TitikLokasi(lat: -7.2225, lng: 110.4147);

      expect(Jarak.antara(null, titik), isNull);
      expect(Jarak.antara(titik, null), isNull);
      expect(Jarak.antara(null, null), isNull);
    });

    test('koordinat di luar rentang ditolak', () {
      expect(
        Jarak.antara(
          const TitikLokasi(lat: -95, lng: 0),
          const TitikLokasi(lat: 0, lng: 0),
        ),
        isNull,
      );
    });

    test('label ditulis dengan satuan yang sesuai', () {
      expect(Jarak.label(null), isNull);
      expect(Jarak.label(0.4), '400 m');
      expect(Jarak.label(45.32), '45.3 km');
    });
  });

  group('Widget jarak', () {
    testWidgets('menampilkan angka jarak', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: JarakInfo(jarak: 45.32))),
      );

      expect(find.text('45.3 km'), findsOneWidget);
      expect(find.text('Perkiraan jarak tempuh'), findsOneWidget);
    });
  });

  group('Preview foto tanpa Image.file', () {
    testWidgets('foto terpilih ditampilkan tanpa Image.file', (
      WidgetTester tester,
    ) async {
      // `Image.file` tidak didukung di Flutter Web dan membuat aplikasi
      // crash. Preview harus memakai byte berkas.
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PhotoPickerField(
              file: XFile.fromData(_bytesPng(), name: 'uji.png'),
              onTap: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(Image), findsOneWidget);

      // Sumber gambarnya harus byte, bukan berkas lokal. `Image.file`
      // melempar assertion di Flutter Web.
      final Image gambar = tester.widget<Image>(find.byType(Image));
      expect(gambar.image, isA<MemoryImage>());
      expect(gambar.image, isNot(isA<FileImage>()));

      expect(tester.takeException(), isNull);
    });

    testWidgets('tanpa foto menampilkan ajakan memotret', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: PhotoPickerField(onTap: () {})),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Ketuk untuk mengambil atau memilih foto'),
        findsOneWidget,
      );
      expect(find.byType(Image), findsNothing);
    });
  });
}
