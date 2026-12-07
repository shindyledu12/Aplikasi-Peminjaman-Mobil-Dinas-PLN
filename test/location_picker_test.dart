import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_plnmobile/models/titik_lokasi.dart';
import 'package:flutter_application_plnmobile/pages/loan_application_page.dart';
import 'package:flutter_application_plnmobile/services/location_geocoder.dart';
import 'package:flutter_application_plnmobile/services/peta_tautan.dart';
import 'package:flutter_application_plnmobile/utils/alamat_clipboard.dart';
import 'package:flutter_application_plnmobile/state/loan_state.dart';
import 'package:flutter_application_plnmobile/widgets/map_picker.dart';

import 'helpers/fake_data_services.dart';

/// Alur pemilih lokasi di halaman Ajukan Peminjaman.
///
/// Kuncinya: user cukup mengetuk titik di peta atau mengetik nama tempat,
/// alamatnya diisi sendiri lalu tersimpan ke formulir — tidak ada lagi
/// langkah salin-menyalin dari aplikasi peta lain.
void main() {
  setUpAll(useFakeDataServices);

  /// Membuka sheet pemilih Lokasi Jemput dari formulir yang sudah tampil;
  /// bisa dipanggil berulang kali dalam satu test.
  Future<void> bukaSheetLokasiJemput(WidgetTester tester) async {
    final kolom = find.ancestor(
      of: find.text('Lokasi Jemput (Opsional)'),
      matching: find.byType(InputDecorator),
    );
    await tester.ensureVisible(kolom);
    await tester.pumpAndSettle();
    await tester.tap(kolom);
    await tester.pumpAndSettle();
  }

  Future<void> bukaPemilihLokasiJemput(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      LoanStateScope(
        state: LoanState(),
        child: const MaterialApp(home: LoanApplicationPage()),
      ),
    );
    await tester.pumpAndSettle();

    await bukaSheetLokasiJemput(tester);
  }

  testWidgets('mengetuk peta mengisi dan menyimpan lokasi jemput', (
    WidgetTester tester,
  ) async {
    await bukaPemilihLokasiJemput(tester);

    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.byType(PetaPemilihLokasi), findsOneWidget);

    // Tombol cadangan tetap ada untuk perangkat yang peta onlinenya tidak
    // bisa dimuat.
    expect(find.widgetWithText(OutlinedButton, 'Buka di Peta'), findsOneWidget);

    // Ketuk sedikit di atas dan ke kanan dari tengah peta.
    final peta = find.byType(PetaPemilihLokasi);
    await tester.tapAt(tester.getCenter(peta) + const Offset(48, -34));
    await tester.pumpAndSettle();

    final kolomAlamat = tester.widget<TextField>(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(TextField),
      ),
    );

    // Kolom terisi tanpa diketik, dan ada penanda bahwa nilainya sudah
    // tersimpan otomatis ke formulir.
    expect(kolomAlamat.controller!.text, isNotEmpty);
    expect(find.textContaining('tersimpan otomatis'), findsOneWidget);

    await tester.tap(find.widgetWithText(ElevatedButton, 'Simpan'));
    await tester.pumpAndSettle();

    // Nilai yang sama langsung tampil di formulir.
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text(kolomAlamat.controller!.text), findsOneWidget);
  });

  testWidgets('titik pilihan tetap tersimpan saat pemilih dibuka lagi', (
    WidgetTester tester,
  ) async {
    await bukaPemilihLokasiJemput(tester);

    final peta = find.byType(PetaPemilihLokasi);

    // Ketuk peta untuk memilih titik, lalu simpan.
    await tester.tapAt(tester.getCenter(peta) + const Offset(48, -34));
    await tester.pumpAndSettle();

    final TitikLokasi terpilih = tester
        .widget<PetaPemilihLokasi>(peta)
        .titikAwal!;
    expect(terpilih, isNotNull);

    await tester.tap(find.widgetWithText(ElevatedButton, 'Simpan'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);

    // Dibuka lagi: isinya hanya teks alamat yang tidak membawa koordinat,
    // tapi titik yang tadi dipilih harus tetap ada di peta.
    await bukaSheetLokasiJemput(tester);

    final PetaPemilihLokasi sesudah = tester.widget<PetaPemilihLokasi>(
      find.byType(PetaPemilihLokasi),
    );
    expect(sesudah.titikAwal, isNotNull);
    expect(sesudah.titikAwal!.lat, closeTo(terpilih.lat, 0.0001));
    expect(sesudah.titikAwal!.lng, closeTo(terpilih.lng, 0.0001));
  });

  testWidgets('mengetuk peta lain mengganti titik yang dipilih', (
    WidgetTester tester,
  ) async {
    await bukaPemilihLokasiJemput(tester);

    final peta = find.byType(PetaPemilihLokasi);

    await tester.tapAt(tester.getCenter(peta) + const Offset(-70, 40));
    await tester.pumpAndSettle();

    final TextField pertama = tester.widget<TextField>(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(TextField),
      ),
    );
    final String alamatPertama = pertama.controller!.text;
    expect(alamatPertama, isNotEmpty);

    await tester.tapAt(tester.getCenter(peta) + const Offset(90, -60));
    await tester.pumpAndSettle();

    final TextField kedua = tester.widget<TextField>(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(TextField),
      ),
    );
    expect(kedua.controller!.text, isNotEmpty);
    expect(kedua.controller!.text, isNot(alamatPertama));
  });

  testWidgets('menyeret peta menggeser tampilan tanpa memilih titik', (
    WidgetTester tester,
  ) async {
    await bukaPemilihLokasiJemput(tester);

    final peta = find.byType(PetaPemilihLokasi);

    final String sebelum = tester
        .widget<TextField>(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(TextField),
          ),
        )
        .controller!
        .text;

    await tester.timedDrag(
      peta,
      const Offset(-120, -60),
      const Duration(milliseconds: 300),
    );
    await tester.pumpAndSettle();

    final String sesudah = tester
        .widget<TextField>(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(TextField),
          ),
        )
        .controller!
        .text;

    // Seretan hanya memindahkan peta; kolom alamat baru berubah kalau
    // user mengetuk titik.
    expect(sesudah, sebelum);
  });

  testWidgets('alamat yang diketik manual memasang titik lalu tersimpan', (
    WidgetTester tester,
  ) async {
    // Pencarian alamat dipalsukan supaya tidak butuh jaringan.
    pencariTitikUntukUji = (String alamat) async =>
        const HasilCari(TitikLokasi(lat: -7.5755, lng: 110.4360));
    addTearDown(() => pencariTitikUntukUji = null);

    await bukaPemilihLokasiJemput(tester);

    final kolom = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(TextField),
    );

    await tester.enterText(kolom, 'RSUD Muntilan Kabupaten Magelang');

    // Tunggu tundaan pencarian (1 detik) sampai hasilnya masuk.
    await tester.pump(const Duration(milliseconds: 1050));
    await tester.pumpAndSettle();

    // Titik di peta mengikuti alamat yang diketik, bukan titik lama.
    final PetaPemilihLokasi peta = tester.widget<PetaPemilihLokasi>(
      find.byType(PetaPemilihLokasi),
    );
    expect(peta.titikAwal, isNotNull);
    expect(peta.titikAwal!.lat, closeTo(-7.5755, 0.0001));
    expect(peta.titikAwal!.lng, closeTo(110.4360, 0.0001));
    expect(find.textContaining('mengikuti alamat ini'), findsOneWidget);

    // Nilainya sudah masuk formulir walau tombol Simpan belum ditekan.
    await tester.tap(find.widgetWithText(ElevatedButton, 'Simpan'));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsNothing);
    expect(find.textContaining('RSUD Muntilan'), findsOneWidget);
  });

  testWidgets('alamat hasil salinan dari peta luar ditempel otomatis', (
    WidgetTester tester,
  ) async {
    pencariTitikUntukUji = (String alamat) async =>
        const HasilCari(TitikLokasi(lat: -7.5755, lng: 110.4360));
    addTearDown(() => pencariTitikUntukUji = null);

    // "Buka di Peta" dijawab berhasil, dan clipboard berisi alamat yang
    // barusan disalin user dari Google Maps.
    const MethodChannel kanalPeta = MethodChannel(
      'plugins.flutter.io/url_launcher',
    );
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      kanalPeta,
      (call) async => true,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        kanalPeta,
        null,
      ),
    );

    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData'
          ? <String, dynamic>{
              'text':
                  'Jl. Kartini No.13, Balemulyo, Muntilan, Jawa Tengah '
                  '56411',
            }
          : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    await bukaPemilihLokasiJemput(tester);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Buka di Peta'));
    await tester.pumpAndSettle();

    final kolom = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(TextField),
    );

    // Kembali dari peta lalu menyentuh kolom: alamatnya tertempel sendiri
    // beserta titiknya, tanpa perlu menyalin-tempel.
    await tester.tap(kolom);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    final String isi = tester.widget<TextField>(kolom).controller!.text;
    expect(isi, contains('Jl. Kartini No.13'));
    expect(find.textContaining('tersimpan otomatis'), findsOneWidget);

    final PetaPemilihLokasi peta = tester.widget<PetaPemilihLokasi>(
      find.byType(PetaPemilihLokasi),
    );
    expect(peta.titikAwal, isNotNull);
    expect(peta.titikAwal!.lat, closeTo(-7.5755, 0.0001));
  });

  testWidgets('hasil Bagikan dari peta asli terpasang tanpa salin-ulang', (
    WidgetTester tester,
  ) async {
    // Tautan pendek dari tombol Bagikan dibuka oleh layanan peta; di uji,
    // isinya dipalsukan jadi nama tempat plus koordinatnya.
    resolusiTautanUntukUji = (String tautan) async {
      expect(tautan, 'https://maps.app.goo.gl/AbC123');
      return const HasilClipboard(
        alamat: 'RSUD Muntilan Kabupaten Magelang',
        titik: TitikLokasi(lat: -7.5755, lng: 110.4360),
      );
    };
    addTearDown(() => resolusiTautanUntukUji = null);
    pencariTitikUntukUji = (String alamat) async =>
        fail('titik sudah didapat dari tautan, tidak perlu mencari lagi');
    addTearDown(() => pencariTitikUntukUji = null);

    const MethodChannel kanalPeta = MethodChannel(
      'plugins.flutter.io/url_launcher',
    );
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      kanalPeta,
      (call) async => true,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        kanalPeta,
        null,
      ),
    );

    // Yang tersalin dari peta hanya tautan pendek — persis seperti isi
    // clipboard saat user menekan titik lokasi lalu memilih Bagikan.
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData'
          ? <String, dynamic>{'text': 'https://maps.app.goo.gl/AbC123'}
          : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    await bukaPemilihLokasiJemput(tester);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Buka di Peta'));
    await tester.pumpAndSettle();

    final kolom = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(TextField),
    );

    await tester.tap(kolom);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    // Namanya terisi sendiri dan titiknya persis seperti di peta.
    expect(
      tester.widget<TextField>(kolom).controller!.text,
      'RSUD Muntilan Kabupaten Magelang',
    );

    final PetaPemilihLokasi peta = tester.widget<PetaPemilihLokasi>(
      find.byType(PetaPemilihLokasi),
    );
    expect(peta.titikAwal, isNotNull);
    expect(peta.titikAwal!.lat, closeTo(-7.5755, 0.0001));
    expect(peta.titikAwal!.lng, closeTo(110.4360, 0.0001));
    expect(find.textContaining('persis seperti di peta'), findsOneWidget);
  });

  testWidgets('tautan peta yang ditempel ke kolom dibuka sendiri', (
    WidgetTester tester,
  ) async {
    // Pada aslinya tautan pendek diarahkan Google ke halaman peta yang
    // memuat nama tempat dan koordinatnya; di uji, hasilnya dipalsukan.
    resolusiTautanUntukUji = (String tautan) async {
      expect(tautan, 'https://maps.app.goo.gl/SoUsdPEqaFKQqDiK7');
      return const HasilClipboard(
        alamat: 'PT. PLN (Persero) UP3 Magelang',
        titik: TitikLokasi(lat: -7.4760265, lng: 110.2164585),
      );
    };
    addTearDown(() => resolusiTautanUntukUji = null);
    pencariTitikUntukUji = (String alamat) async =>
        fail('tautan harus dibuka, bukan dicari sebagai alamat');
    addTearDown(() => pencariTitikUntukUji = null);

    await bukaPemilihLokasiJemput(tester);

    final kolom = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(TextField),
    );

    // Skemanya sengaja ditinggal kosong — persis seperti hasil salinan
    // yang terpotong di lapangan.
    await tester.enterText(kolom, '//maps.app.goo.gl/SoUsdPEqaFKQqDiK7');
    await tester.pumpAndSettle();

    // Namanya terisi sendiri dan titiknya persis koordinat dari tautan.
    expect(
      tester.widget<TextField>(kolom).controller!.text,
      'PT. PLN (Persero) UP3 Magelang',
    );

    final PetaPemilihLokasi peta = tester.widget<PetaPemilihLokasi>(
      find.byType(PetaPemilihLokasi),
    );
    expect(peta.titikAwal, isNotNull);
    expect(peta.titikAwal!.lat, closeTo(-7.4760265, 0.0001));
    expect(peta.titikAwal!.lng, closeTo(110.2164585, 0.0001));
    expect(find.textContaining('persis seperti di peta'), findsOneWidget);

    // Nilai yang masuk formulir juga sudah nama tempatnya, bukan tautan.
    await tester.tap(find.widgetWithText(ElevatedButton, 'Simpan'));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsNothing);
    expect(
      find.textContaining('PT. PLN (Persero) UP3 Magelang'),
      findsOneWidget,
    );
  });

  testWidgets('tempat yang belum ada di peta tetap dapat titik perkiraan', (
    WidgetTester tester,
  ) async {
    // Peta terbatas: ada tempat yang tidak ada di layanan mana pun, tapi
    // pencarian tetap menghasilkan perkiraan berdasarkan nama wilayahnya.
    pencariTitikUntukUji = (String alamat) async => const HasilCari(
      TitikLokasi(lat: -7.4706, lng: 110.2178),
      kurangTepat: true,
    );
    addTearDown(() => pencariTitikUntukUji = null);

    await bukaPemilihLokasiJemput(tester);

    final kolom = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(TextField),
    );

    await tester.enterText(kolom, 'Dusun Kaliurang, Grabag, Magelang');
    await tester.pump(const Duration(milliseconds: 1050));
    await tester.pumpAndSettle();

    // Titik perkiraan tetap dipasang supaya bisa dikoreksi dengan ketukan.
    final PetaPemilihLokasi peta = tester.widget<PetaPemilihLokasi>(
      find.byType(PetaPemilihLokasi),
    );
    expect(peta.titikAwal, isNotNull);
    expect(peta.titikAwal!.lat, closeTo(-7.4706, 0.0001));

    // Kolom ditandai supaya user tahu nilainya masih perkiraan.
    expect(tester.widget<TextField>(kolom).controller!.text, startsWith('± '));
    expect(find.textContaining('titik perkiraan'), findsOneWidget);
  });

  testWidgets('alamat yang tidak ketemu tetap tersimpan dan titik tetap ada', (
    WidgetTester tester,
  ) async {
    pencariTitikUntukUji = (String alamat) async => const HasilCari(null);
    addTearDown(() => pencariTitikUntukUji = null);

    await bukaPemilihLokasiJemput(tester);

    final peta = find.byType(PetaPemilihLokasi);

    // User sudah mengetuk titik yang benar lebih dulu.
    await tester.tap(peta);
    await tester.pumpAndSettle();

    final double latSebelum = tester
        .widget<PetaPemilihLokasi>(peta)
        .titikAwal!
        .lat;

    await tester.enterText(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(TextField),
      ),
      'Gang Senggol, Grabag, Magelang',
    );
    await tester.pump(const Duration(milliseconds: 1050));
    await tester.pumpAndSettle();

    // Alamatnya tidak jadi diganti, dan titik lama tidak sampai hilang.
    final PetaPemilihLokasi petaSesudah = tester.widget<PetaPemilihLokasi>(
      peta,
    );
    expect(petaSesudah.titikAwal, isNotNull);
    expect(petaSesudah.titikAwal!.lat, closeTo(latSebelum, 0.0001));
    expect(find.textContaining('belum ada di peta'), findsOneWidget);
  });

  testWidgets('banyak hasil pencarian ditawarkan sebagai pilihan user', (
    WidgetTester tester,
  ) async {
    // Nama tempat yang mirip dengan tempat lain: layanan mengirim dua
    // kandidat dan user yang memilih mana yang benar.
    pencariTitikUntukUji = (String alamat) async => const HasilCari(
      TitikLokasi(lat: -7.58111, lng: 110.29278),
      opsi: <OpsiCari>[
        OpsiCari(
          titik: TitikLokasi(lat: -7.58111, lng: 110.29278),
          nama: 'RSUD Muntilan',
          wilayah: 'Muntilan, Magelang',
        ),
        OpsiCari(
          titik: TitikLokasi(lat: -7.58333, lng: 110.29000),
          nama: 'RSUD Muntilan Barat',
          wilayah: 'Muntilan, Magelang',
        ),
      ],
    );
    addTearDown(() => pencariTitikUntukUji = null);

    await bukaPemilihLokasiJemput(tester);

    await tester.enterText(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(TextField),
      ),
      'RSUD Muntilan Kabupaten Magelang',
    );
    await tester.pump(const Duration(milliseconds: 1050));
    await tester.pumpAndSettle();

    expect(
      find.text('Hasil pencarian — pilih lokasi yang benar'),
      findsOneWidget,
    );
    expect(find.text('RSUD Muntilan'), findsOneWidget);
    expect(find.text('RSUD Muntilan Barat'), findsOneWidget);

    // User memilih kandidat kedua karena itu memang tempat yang dicari.
    await tester.tap(find.text('RSUD Muntilan Barat'));
    await tester.pumpAndSettle();

    final kolom = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(TextField),
    );
    expect(
      tester.widget<TextField>(kolom).controller!.text,
      'RSUD Muntilan Barat',
    );

    // Marker pindah persis ke koordinat kandidat yang dipilih.
    final PetaPemilihLokasi peta = tester.widget<PetaPemilihLokasi>(
      find.byType(PetaPemilihLokasi),
    );
    expect(peta.titikAwal!.lat, closeTo(-7.58333, 0.0001));
    expect(peta.titikAwal!.lng, closeTo(110.29000, 0.0001));
    expect(find.textContaining('daftar hasil pencarian'), findsOneWidget);

    // Daftar ditutup begitu pilihan dibuat.
    expect(
      find.text('Hasil pencarian — pilih lokasi yang benar'),
      findsNothing,
    );
    expect(find.text('RSUD Muntilan'), findsNothing);
  });

  testWidgets('gagal jaringan menampilkan pesan gangguan, bukan "tidak ada"', (
    WidgetTester tester,
  ) async {
    pencariTitikUntukUji = (String alamat) async =>
        const HasilCari(null, galat: GalatCari.jaringan);
    addTearDown(() => pencariTitikUntukUji = null);

    await bukaPemilihLokasiJemput(tester);

    await tester.enterText(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(TextField),
      ),
      'RSUD Muntilan Kabupaten Magelang',
    );
    await tester.pump(const Duration(milliseconds: 1050));
    await tester.pumpAndSettle();

    // User tahu masalahnya di jaringan dan bisa mencoba lagi, bukan
    // disuruh mencari alamat lain karena dikira tempatnya tidak ada.
    expect(find.textContaining('Koneksi internet bermasalah'), findsOneWidget);
    expect(find.textContaining('belum ada di peta'), findsNothing);
  });

  testWidgets('tautan yang tidak terbaca menjelaskan masalahnya sendiri', (
    WidgetTester tester,
  ) async {
    resolusiTautanUntukUji = (String tautan) async =>
        const HasilClipboard(galat: GalatTautan.tidakTerbaca);
    addTearDown(() => resolusiTautanUntukUji = null);
    pencariTitikUntukUji = (String alamat) async =>
        fail('tautan tidak boleh dicari sebagai alamat');
    addTearDown(() => pencariTitikUntukUji = null);

    await bukaPemilihLokasiJemput(tester);

    await tester.enterText(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(TextField),
      ),
      'https://maps.app.goo.gl/AbC123',
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining('tidak memuat lokasi yang bisa dibaca'),
      findsOneWidget,
    );
    expect(find.textContaining('Bagikan → Salin'), findsOneWidget);
  });
}
