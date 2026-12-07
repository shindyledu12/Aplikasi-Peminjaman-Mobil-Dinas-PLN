// Pengujian form Input BBM dan Input Daya Listrik, khususnya perilaku
// OPSIONAL-nya sesuai aturan bisnis:
//
// 1. Tanpa BBM dan tanpa foto  -> perjalanan tetap ditutup, tanpa transaksi.
// 2. Data BBM tanpa foto       -> transaksi tersimpan, field foto kosong.
// 3. Foto tanpa data BBM       -> bukti diunggah, perjalanan tetap ditutup.
// 4. Data lengkap + foto       -> transaksi tersimpan beserta nama bukti.
// 5. Unggah foto gagal         -> isian dipertahankan, tidak ada klaim sukses.
// 6. Simpan dua kali           -> hanya satu kali penyimpanan (tidak dobel).
//
// Foto dipilih memakai platform image_picker palsu, jadi tidak butuh
// perangkat nyata; berkas PNG sungguhan dipakai supaya alur pemeriksaan
// isi berkas (magic number) ikut teruji.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_plnmobile/data/vehicle_data.dart';
import 'package:flutter_application_plnmobile/models/user_loan.dart';
import 'package:flutter_application_plnmobile/models/vehicle.dart';
import 'package:flutter_application_plnmobile/pages/charging_input_page.dart';
import 'package:flutter_application_plnmobile/pages/fuel_input_page.dart';
import 'package:flutter_application_plnmobile/pages/queue_page.dart';
import 'package:flutter_application_plnmobile/services/api_fuel_service.dart';
import 'package:flutter_application_plnmobile/services/api_reference_service.dart';
import 'package:flutter_application_plnmobile/services/api_trip_completion_service.dart';
import 'package:flutter_application_plnmobile/services/data_result.dart';
import 'package:flutter_application_plnmobile/state/auth_state.dart';
import 'package:flutter_application_plnmobile/state/loan_state.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';

import 'helpers/fake_data_services.dart';

void main() {
  final vehicle = dummyVehicles.first;

  final loan = UserLoan(
    kdPeminjaman: 'PJM-SAVE',
    vehicle: vehicle,
    borrowerName: 'Budi Santoso',
    borrowerPhone: '087999999999',
    startDate: '21 Sep 2026',
    startTime: '09.00',
    returnDate: '21 Sep 2026',
    returnTime: '15.00',
    destination: 'Kantor Pusat',
    status: UserLoanStatus.berjalan,
    driverName: 'Joko',
    driverPhone: '081234567890',
    trip: const UserTrip(id: 'PRJ-SAVE', kmAwal: 45, kmAkhir: 90),
  );

  late _FakeImagePicker picker;

  late _CatatFuelService fuel;
  late _CatatTripService trip;

  setUp(() async {
    useFakeDataServices();

    // Foto disiapkan sebagai byte di memori (XFile.fromData). Halaman
    // membaca isinya lewat XFile.readAsBytes, jadi pemeriksaan magic
    // number tetap teruji tanpa membuka berkas sungguhan — baca berkas
    // nyata tidak pernah selesai di dalam zona FakeAsync widget test.
    picker = _FakeImagePicker([
      XFile.fromData(
        Uint8List.fromList(_pngSatuPixel),
        name: 'IMG_9999.heic',
        path: 'IMG_9999.heic',
      ),
    ]);
    ImagePickerPlatform.instance = picker;

    fuel = _CatatFuelService(ApiFuelService.testFactory!());
    trip = _CatatTripService(ApiTripCompletionService.testFactory!());
  });

  tearDown(() {
    ImagePickerPlatform.instance = _RestoreImagePicker();
  });

  /// Membungkus halaman dengan scope state yang sama seperti aplikasi.
  ///
  /// Scope-nya berada di LUAR MaterialApp, supaya tetap ada saat halaman
  /// menavigasi ke QueuePage dengan `pushAndRemoveUntil` (yang menghapus
  /// seluruh route MaterialApp, termasuk kalau scope-nya jadi anak
  /// MaterialApp). Di aplikasi nyata, scope ini ada di root `main()`.
  Widget bungkus(Widget page) => AuthStateScope(
    state: AuthState(),
    child: LoanStateScope(
      state: LoanState(),
      child: MaterialApp(home: page),
    ),
  );

  Widget halamanBbm() => FuelInputPage(
    vehicle: vehicle,
    loan: loan,
    service: fuel,
    referenceService: ApiReferenceService.testFactory!(),
    tripService: trip,
    initialKm: 90,
    kmAwal: 45,
  );

  Finder cariSimpan() => find.widgetWithText(ElevatedButton, 'Simpan');

  /// Memilih foto lewat tombol unggah + sheet sumber gambar.
  Future<void> pilihFoto(WidgetTester tester) async {
    final tombol = find.text('Upload bukti (opsional)');
    await tester.ensureVisible(tombol);
    await tester.pumpAndSettle();
    await tester.tap(tombol);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pilih dari Galeri'));
    await tester.pumpAndSettle();
  }

  // Menekan tombol sering menyisakan timer SnackBar; diakhiri dengan
  // pump beberapa detik supaya timer-nya benar-benar habis.
  Future<void> bersihkanSnackBar(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  }

  group('Skenario 1 — tanpa BBM dan tanpa foto', () {
    testWidgets('perjalanan ditutup tanpa membuat transaksi', (tester) async {
      await tester.pumpWidget(bungkus(halamanBbm()));
      await tester.pumpAndSettle();

      expect(cariSimpan(), findsOneWidget);
      expect(
        tester.widget<ElevatedButton>(cariSimpan()).onPressed,
        isNotNull,
        reason: 'Simpan harus tetap aktif walau seluruh form kosong',
      );

      await tester.ensureVisible(cariSimpan());
      await tester.tap(cariSimpan());
      await tester.pumpAndSettle();

      expect(trip.panggil, 1, reason: 'perjalanan ditutup lewat layanan');
      expect(trip.kendaraanTerakhir, vehicle.code);
      expect(
        fuel.simpanDipanggil,
        0,
        reason: 'tanpa liter tidak boleh ada transaksi BBM',
      );
      expect(fuel.unggahDipanggil, 0, reason: 'tanpa foto tidak ada unggahan');
      expect(find.byType(QueuePage), findsOneWidget);

      await bersihkanSnackBar(tester);
    });
  });

  group('Skenario 2 — data BBM tanpa foto', () {
    testWidgets('transaksi tersimpan dengan field foto kosong', (tester) async {
      await tester.pumpWidget(bungkus(halamanBbm()));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).first, '20');
      await tester.ensureVisible(cariSimpan());
      await tester.tap(cariSimpan());
      await tester.pumpAndSettle();

      expect(fuel.simpanDipanggil, 1);
      expect(fuel.literTerakhir, 20);
      expect(
        fuel.fotoTerakhir,
        '',
        reason: 'foto tidak dipilih, jadi field foto wajib tetap kosong',
      );
      expect(
        trip.panggil,
        0,
        reason: 'penutupan perjalanan ikut lewat transaksi BBM',
      );
      expect(find.byType(QueuePage), findsOneWidget);

      await bersihkanSnackBar(tester);
    });
  });

  group('Skenario 3 — foto tanpa data BBM', () {
    testWidgets('bukti diunggah, perjalanan ditutup tanpa transaksi', (
      tester,
    ) async {
      await tester.pumpWidget(bungkus(halamanBbm()));
      await tester.pumpAndSettle();

      await pilihFoto(tester);

      expect(picker.callCount, 1);
      expect(
        picker.sumberTerakhir,
        ImageSource.gallery,
        reason: 'menu "Pilih dari Galeri" harus benar-benar memilih galeri',
      );
      expect(fuel.unggahDipanggil, 1);
      expect(
        fuel.namaFileUnggah,
        'IMG_9999.png',
        reason: 'ekstensi mengikuti isi berkas, bukan nama asli .heic',
      );
      // Pratinjau memakai byte hasil baca berkas dan unggahan mengirim byte
      // yang sama, bukan lokasi berkas dart:io — inilah yang membuat alur
      // bukti tetap jalan di web (Chrome) maupun di HP.
      expect(fuel.fotoUnggahan, _pngSatuPixel);
      expect(
        tester
            .widgetList<Image>(find.byType(Image))
            .where((Image gambar) => gambar.image is MemoryImage),
        hasLength(1),
        reason: 'pratinjau foto bukti harus MemoryImage, bukan Image.file',
      );
      expect(find.text('Bukti tersimpan di server'), findsOneWidget);

      await tester.ensureVisible(cariSimpan());
      await tester.tap(cariSimpan());
      await tester.pumpAndSettle();

      expect(
        fuel.simpanDipanggil,
        0,
        reason: 'tanpa liter tidak ada transaksi',
      );
      expect(trip.panggil, 1, reason: 'perjalanan tetap ditutup');
      expect(find.byType(QueuePage), findsOneWidget);

      await bersihkanSnackBar(tester);
    });
  });

  group('Skenario 4 — data lengkap dan foto', () {
    testWidgets('transaksi tersimpan beserta nama bukti di server', (
      tester,
    ) async {
      await tester.pumpWidget(bungkus(halamanBbm()));
      await tester.pumpAndSettle();

      await pilihFoto(tester);
      expect(find.text('Bukti tersimpan di server'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).first, '20');
      await tester.ensureVisible(cariSimpan());
      await tester.tap(cariSimpan());
      await tester.pumpAndSettle();

      expect(fuel.simpanDipanggil, 1);
      expect(fuel.literTerakhir, 20);
      expect(
        fuel.fotoTerakhir,
        'bukti_test.jpg',
        reason: 'nama file hasil unggah yang dikirim bersama transaksi',
      );
      expect(find.byType(QueuePage), findsOneWidget);

      await bersihkanSnackBar(tester);
    });
  });

  group('Skenario 5 — unggah foto gagal', () {
    testWidgets('isian dipertahankan dan tidak ada klaim sukses', (
      tester,
    ) async {
      fuel.unggahSelaluGagal = true;

      await tester.pumpWidget(bungkus(halamanBbm()));
      await tester.pumpAndSettle();

      await pilihFoto(tester);

      expect(
        find.textContaining('Gagal mengunggah'),
        findsOneWidget,
        reason: 'status area unggahan berubah jadi gagal',
      );

      // SnackBar kegagalan unggahan otomatis menutupi bagian bawah layar,
      // persis di lokasi tombol Simpan. Biarkan habis dulu supaya tap
      // berikutnya benar-benar mengenai tombolnya.
      await bersihkanSnackBar(tester);

      await tester.enterText(find.byType(TextFormField).first, '20');
      await tester.ensureVisible(cariSimpan());
      await tester.tap(cariSimpan());
      await tester.pumpAndSettle();

      expect(
        fuel.simpanDipanggil,
        0,
        reason: 'foto yang belum tersimpan menahan penyimpanan',
      );
      expect(trip.panggil, 0);
      expect(
        find.textContaining('Foto bukti belum tersimpan'),
        findsOneWidget,
        reason: 'pesan error jelas, bukan pesan sukses',
      );
      expect(
        find.widgetWithText(TextFormField, '20'),
        findsOneWidget,
        reason: 'isian user tidak hilang',
      );

      // Foto dilepas -> Simpan berfungsi lagi dan perjalanan tersimpan.
      await bersihkanSnackBar(tester);
      await tester.ensureVisible(find.byIcon(Icons.close));
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      await tester.ensureVisible(cariSimpan());
      await tester.tap(cariSimpan());
      await tester.pumpAndSettle();

      expect(fuel.simpanDipanggil, 1);
      expect(fuel.fotoTerakhir, '');
      expect(find.byType(QueuePage), findsOneWidget);

      await bersihkanSnackBar(tester);
    });
  });

  group('Skenario 6 — penyimpanan tidak dobel', () {
    testWidgets('Simpan yang ditekan dua kali hanya menyimpan sekali', (
      tester,
    ) async {
      // Penyimpanan ditahan supaya tombol masih "sedang bekerja" saat
      // ditekan kedua kali — inilah kondisi nyata yang diuji guard-nya.
      final penahan = Completer<void>();
      fuel.tahanSimpan = penahan;

      await tester.pumpWidget(bungkus(halamanBbm()));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).first, '20');
      await tester.ensureVisible(cariSimpan());
      await tester.tap(cariSimpan());
      await tester.pump();

      expect(fuel.simpanDipanggil, 1, reason: 'penekanan pertama jalan');

      // Selama menyimpan, isian tombolnya diganti spinner sehingga teks
      // "Simpan" hilang — cari tombolnya sebagai satu-satunya ElevatedButton.
      final tombol = find.byType(ElevatedButton);
      expect(tombol, findsOneWidget);
      expect(
        tester.widget<ElevatedButton>(tombol).onPressed,
        isNull,
        reason: 'tombol nonaktif selama penyimpanan berjalan',
      );

      // Ditekan lagi saat masih berjalan; tombol sudah nonaktif sehingga
      // tap-nya tidak memicu apa pun. Guard `_isSaving` di halaman tetap
      // jadi pengaman kedua kalau tombol sempat aktif lagi.
      await tester.tap(tombol, warnIfMissed: false);
      await tester.pump();

      expect(
        fuel.simpanDipanggil,
        1,
        reason: 'tidak boleh ada transaksi ganda dari satu penekanan ganda',
      );

      penahan.complete();
      await tester.pumpAndSettle();

      expect(fuel.simpanDipanggil, 1);
      expect(trip.panggil, 0);
      expect(find.byType(QueuePage), findsOneWidget);

      await bersihkanSnackBar(tester);
    });
  });

  group('Form daya listrik mengikuti aturan yang sama', () {
    Widget halamanListrik() => ChargingInputPage(
      vehicle: vehicle,
      loan: loan,
      service: fuel,
      referenceService: ApiReferenceService.testFactory!(),
      tripService: trip,
      initialKm: 90,
      kmAwal: 45,
    );

    testWidgets('tanpa kWh dan tanpa foto: perjalanan tetap ditutup', (
      tester,
    ) async {
      await tester.pumpWidget(bungkus(halamanListrik()));
      await tester.pumpAndSettle();

      expect(
        tester.widget<ElevatedButton>(cariSimpan()).onPressed,
        isNotNull,
        reason: 'Simpan harus tetap aktif walau seluruh form kosong',
      );

      await tester.ensureVisible(cariSimpan());
      await tester.tap(cariSimpan());
      await tester.pumpAndSettle();

      expect(trip.panggil, 1);
      expect(
        fuel.simpanListrikDipanggil,
        0,
        reason: 'tanpa kWh tidak ada transaksi',
      );
      expect(find.byType(QueuePage), findsOneWidget);

      await bersihkanSnackBar(tester);
    });

    testWidgets('data listrik tanpa foto: transaksi tersimpan', (tester) async {
      await tester.pumpWidget(bungkus(halamanListrik()));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).first, '10');
      await tester.ensureVisible(cariSimpan());
      await tester.tap(cariSimpan());
      await tester.pumpAndSettle();

      expect(fuel.simpanListrikDipanggil, 1);
      expect(fuel.kwhTerakhir, 10);
      expect(
        fuel.fotoListrikTerakhir,
        '',
        reason: 'foto tidak dipilih, jadi field foto tetap kosong',
      );
      expect(trip.panggil, 0, reason: 'penutupan ikut lewat transaksi listrik');
      expect(find.byType(QueuePage), findsOneWidget);

      await bersihkanSnackBar(tester);
    });

    testWidgets('data listrik dengan foto: bukti ikut tersimpan', (
      tester,
    ) async {
      await tester.pumpWidget(bungkus(halamanListrik()));
      await tester.pumpAndSettle();

      await pilihFoto(tester);
      expect(find.text('Bukti tersimpan di server'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).first, '10');
      await tester.ensureVisible(cariSimpan());
      await tester.tap(cariSimpan());
      await tester.pumpAndSettle();

      expect(fuel.simpanListrikDipanggil, 1);
      expect(
        fuel.fotoListrikTerakhir,
        'bukti_test.jpg',
        reason: 'nama file bukti unggahan dikirim bersama transaksi listrik',
      );
      expect(find.byType(QueuePage), findsOneWidget);

      await bersihkanSnackBar(tester);
    });
  });

  group('Sheet sumber foto di desktop', () {
    /// Menekan tombol unggah pada form supaya sheet sumber foto terbuka.
    Future<void> bukaSheetFoto(WidgetTester tester) async {
      final tombol = find.text('Upload bukti (opsional)');
      await tester.ensureVisible(tombol);
      await tester.pumpAndSettle();
      await tester.tap(tombol);
      await tester.pumpAndSettle();
    }

    /// Memastikan "Ambil Foto" diganti keterangan, lalu galeri dipilih.
    Future<void> pilihGaleri(WidgetTester tester) async {
      expect(
        find.text('Ambil Foto'),
        findsNothing,
        reason: 'desktop tidak punya kamera yang bisa dibuka',
      );
      expect(
        find.text('Kamera tidak tersedia di browser desktop'),
        findsOneWidget,
      );
      expect(find.text('Pilih dari Galeri'), findsOneWidget);

      await tester.tap(find.text('Pilih dari Galeri'));
      await tester.pumpAndSettle();
    }

    testWidgets('form BBM: kamera diganti keterangan, galeri tetap jalan', (
      tester,
    ) async {
      // Meniru Chrome di Windows/macOS/Linux. Override-nya di-reset di
      // finally karena framework memeriksa variabel debug foundation tepat
      // setelah badan tes selesai, sebelum addTearDown sempat berjalan.
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await tester.pumpWidget(bungkus(halamanBbm()));
        await tester.pumpAndSettle();

        await bukaSheetFoto(tester);
        await pilihGaleri(tester);

        expect(picker.sumberTerakhir, ImageSource.gallery);
        expect(fuel.unggahDipanggil, 1, reason: 'unggahan tetap berjalan');
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('form listrik: kamera juga diganti keterangan', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await tester.pumpWidget(
          bungkus(
            ChargingInputPage(
              vehicle: vehicle,
              loan: loan,
              service: fuel,
              referenceService: ApiReferenceService.testFactory!(),
              tripService: trip,
              initialKm: 90,
              kmAwal: 45,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await bukaSheetFoto(tester);
        await pilihGaleri(tester);

        expect(picker.sumberTerakhir, ImageSource.gallery);
        expect(fuel.unggahDipanggil, 1, reason: 'unggahan tetap berjalan');
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });
}

/// FuelService yang menghitung panggilan lalu mendelegasikan ke fake
/// offline, supaya perilaku state (peminjaman selesai) tetap sama dengan
/// versi palsu bawaan.
class _CatatFuelService implements FuelService {
  _CatatFuelService(this._asli);

  final FuelService _asli;

  int simpanDipanggil = 0;
  int simpanListrikDipanggil = 0;
  int unggahDipanggil = 0;
  int literTerakhir = 0;
  double? kwhTerakhir;
  String? fotoTerakhir;
  String? fotoListrikTerakhir;
  String? namaFileUnggah;

  /// Isi berkas yang dikirim saat mengunggah.
  ///
  /// Dipakai memastikan unggahan memakai byte hasil `XFile.readAsBytes`,
  /// bukan lokasi berkas `dart:io` yang tidak tersedia di web.
  List<int>? fotoUnggahan;

  /// Dipakai skenario 5: unggahan selalu gagal seperti jaringan terputus.
  bool unggahSelaluGagal = false;

  /// Dipakai skenario 6: kalau diisi, penyimpanan menunggu future ini dulu
  /// sehingga tombol Simpan terlihat "masih bekerja" untuk ditekan ulang.
  Completer<void>? tahanSimpan;

  @override
  Future<DataResult<FuelResult>> saveFuel({
    required Vehicle vehicle,
    required String kdBbm,
    required int liter,
    required int hargaPerLiter,
    required int km,
    required DateTime tanggal,
    String keterangan = '',
    String foto = '',
    bool selesaiPerjalanan = false,
    String? kdPeminjaman,
    int? kmAwal,
  }) async {
    simpanDipanggil++;
    literTerakhir = liter;
    fotoTerakhir = foto;

    final Completer<void>? penahan = tahanSimpan;
    if (penahan != null && !penahan.isCompleted) {
      await penahan.future;
    }

    return _asli.saveFuel(
      vehicle: vehicle,
      kdBbm: kdBbm,
      liter: liter,
      hargaPerLiter: hargaPerLiter,
      km: km,
      tanggal: tanggal,
      keterangan: keterangan,
      foto: foto,
      selesaiPerjalanan: selesaiPerjalanan,
      kdPeminjaman: kdPeminjaman,
      kmAwal: kmAwal,
    );
  }

  @override
  Future<DataResult<ChargingResult>> saveCharging({
    required Vehicle vehicle,
    required String kdTarif,
    required double kwh,
    required int km,
    required DateTime tanggal,
    String keterangan = '',
    String foto = '',
    bool selesaiPerjalanan = false,
    String? kdPeminjaman,
    int? kmAwal,
  }) {
    simpanListrikDipanggil++;
    kwhTerakhir = kwh;
    fotoListrikTerakhir = foto;

    return _asli.saveCharging(
      vehicle: vehicle,
      kdTarif: kdTarif,
      kwh: kwh,
      km: km,
      tanggal: tanggal,
      keterangan: keterangan,
      foto: foto,
      selesaiPerjalanan: selesaiPerjalanan,
      kdPeminjaman: kdPeminjaman,
      kmAwal: kmAwal,
    );
  }

  @override
  Future<DataResult<UploadResult>> uploadProof({
    String filePath = '',
    List<int>? bytes,
    String kdUser = '',
    String kdPeminjaman = '',
    String jenis = 'bukti_bbm',
    String? filename,
  }) {
    unggahDipanggil++;
    namaFileUnggah = filename;
    fotoUnggahan = bytes;

    if (unggahSelaluGagal) {
      return Future<DataResult<UploadResult>>.value(
        const DataResult<UploadResult>.error('Simulasi jaringan terputus.'),
      );
    }

    return _asli.uploadProof(
      filePath: filePath,
      bytes: bytes,
      kdUser: kdUser,
      kdPeminjaman: kdPeminjaman,
      jenis: jenis,
      filename: filename,
    );
  }
}

/// TripCompletionService yang menghitung panggilan lalu mendelegasikan.
class _CatatTripService implements TripCompletionService {
  _CatatTripService(this._asli);

  final TripCompletionService _asli;

  int panggil = 0;
  String? kendaraanTerakhir;
  int? kmAkhirTerakhir;

  @override
  Future<DataResult<String>> selesaikanPerjalanan({
    required String kdKendaraan,
    String? kdPeminjaman,
    int? kmAkhir,
    int? kmAwal,
    String? keterangan,
  }) {
    panggil++;
    kendaraanTerakhir = kdKendaraan;
    kmAkhirTerakhir = kmAkhir;

    return _asli.selesaikanPerjalanan(
      kdKendaraan: kdKendaraan,
      kdPeminjaman: kdPeminjaman,
      kmAkhir: kmAkhir,
      kmAwal: kmAwal,
      keterangan: keterangan,
    );
  }
}

/// Platform image_picker palsu: mengembalikan berkas yang sudah disiapkan
/// test tanpa membuka galeri sungguhan.
///
/// `getImage` dan `getImageFromSource` ikut di-override karena
/// `image_picker` memanggil `getImageFromSource`, yang pada kelas dasar
/// meneruskan ke `getImage`. Meng-override `pickImage` saja tidak cukup.
class _FakeImagePicker extends ImagePickerPlatform {
  _FakeImagePicker(this.files);

  List<XFile> files;
  int callCount = 0;
  ImageSource? sumberTerakhir;

  /// Mengembalikan foto seolah dipilih dari galeri/kamera.
  Future<XFile?> _ambil(ImageSource source) async {
    callCount++;
    sumberTerakhir = source;
    if (files.isEmpty) {
      return null;
    }
    return files.removeAt(0);
  }

  @override
  Future<XFile?> getImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
  }) => _ambil(source);

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) => _ambil(source);

  @override
  Future<PickedFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    final file = await _ambil(source);
    return file == null ? null : PickedFile(file.path);
  }

  @override
  Future<List<PickedFile>?> pickMultiImage({
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    bool requestFullMetadata = true,
  }) async => null;
}

/// Platform image_picker asli, dipakai untuk mengembalikan kondisi setelah
/// test selesai.
class _RestoreImagePicker extends ImagePickerPlatform {}

/// PNG 1x1 transparan, berkas uji paling ringan.
const List<int> _pngSatuPixel = <int>[
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0A,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0x00,
  0x01,
  0x00,
  0x00,
  0x05,
  0x00,
  0x01,
  0x0D,
  0x0A,
  0x2D,
  0xB4,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
];
