import 'package:flutter/material.dart';

import '../models/driver_task.dart';
import '../models/fueling_request.dart';
import '../services/api_driver_service.dart';
import '../services/api_driver_task_service.dart';
import '../services/driver_task_local_store.dart';
import '../services/api_fueling_request_service.dart';

/// Menyimpan penugasan Driver beserta pengajuan pengisiannya.
///
/// Satu state dipakai bersama oleh Beranda, Kendaraan Saya, dan halaman detail
/// supaya tahap tugas yang tampil selalu sama di semua halaman.
class DriverTaskState extends ChangeNotifier {
  DriverTaskState({
    DriverTaskService? taskService,
    FillingRequestService? fuelingService,
  }) : _taskService = taskService ?? ApiDriverAssignmentService(),
       _fuelingService = fuelingService ?? ApiFuelingRequestService.create();

  final DriverTaskService _taskService;
  final FillingRequestService _fuelingService;

  List<DriverTask> _tasks = const <DriverTask>[];
  List<FillingRequest> _requests = const <FillingRequest>[];

  bool _loading = false;
  bool _refreshingDiamDiam = false;
  bool _loaded = false;
  String? _error;

  /// Kode driver yang sedang login; jadi penyaring utama semua penugasan.
  String? _kdDriver;

  /// True kalau akun login belum ditautkan ke baris driver mana pun.
  ///
  /// Keadaan ini harus dibedakan dari "belum ada penugasan". Kalau keduanya
  /// disamakan, Driver melihat "Belum Ada Penugasan" padahal sebenarnya
  /// penugasannya ada dan hanya gagal dibaca karena akunnya belum terhubung.
  bool get akunBelumTerhubung => _akunBelumTerhubung;
  bool _akunBelumTerhubung = false;

  /// True kalau backend belum mendukung aksi Driver.
  ///
  /// Endpoint `alur_driver.php` belum ada di server yang sedang berjalan.
  /// Selama begitu, progres Driver disimpan di perangkat supaya alurnya tetap
  /// bisa dijalankan dan dicoba.
  bool get serverBelumSiap => _serverBelumSiap;
  bool _serverBelumSiap = false;

  /// True kalau ada progres Driver yang baru disimpan di perangkat.
  bool get adaProgresLokal => _adaProgresLokal;
  bool _adaProgresLokal = false;

  /// Kode driver yang berhasil diselesaikan, mis. "A001".
  String? get kdDriver => _kdDriver;

  /// Nama dan nomor telepon akun yang sedang login.
  ///
  /// Disimpan supaya muat ulang berikutnya tetap bisa menyelesaikan kode
  /// driver, walau pemanggil tidak mengirimkannya lagi.
  String? _nama;
  String? _noTelp;

  /// Semua penugasan milik driver yang sedang login.
  List<DriverTask> get tasks => List.unmodifiable(_tasks);

  /// Semua pengajuan pengisian milik driver yang sedang login.
  List<FillingRequest> get requests => List.unmodifiable(_requests);

  /// Pengajuan pengisian energi mandiri (tanpa penugasan peminjaman).
  List<FillingRequest> get pengajuanMandiri => _requests
      .where((FillingRequest r) => r.isMandiri)
      .toList(growable: false);

  bool get isLoading => _loading;
  bool get isLoaded => _loaded;
  String? get error => _error;

  /// Penugasan yang sudah diterima Driver dan belum selesai.
  ///
  /// Berbeda dengan [penugasanBaru]: di sini Driver sudah menerimanya, jadi
  /// yang perlu dilakukan berikutnya adalah mengajukan pengisian dan
  /// menjalankan perjalanan.
  List<DriverTask> get tugasAktif => _tasks
      .where((DriverTask t) => t.bolehDikerjakan && t.accDriver && !t.riwayat)
      .toList(growable: false);

  /// Penugasan yang menunggu Driver menerimanya.
  ///
  /// Ini yang ditampilkan di bagian "Pengajuan Terbaru" dengan tombol
  /// "Terima Pengajuan".
  List<DriverTask> get penugasanBaru => _tasks
      .where((DriverTask t) => t.bolehDikerjakan && !t.accDriver && !t.riwayat)
      .toList(growable: false);

  /// Jumlah penugasan yang menunggu Driver menerima.
  int get jumlahPengajuanBaru => penugasanBaru.length;

  /// Semua penugasan yang masih boleh dikerjakan Driver.
  ///
  /// Dipakai halaman daftar penugasan yang dibuka dari "Lihat Semua".
  List<DriverTask> get semuaPenugasan => _tasks
      .where((DriverTask t) => t.bolehDikerjakan && !t.riwayat)
      .toList(growable: false);

  /// Jumlah penugasan yang sedang dikerjakan Driver.
  int get jumlahTugasAktif => tugasAktif.length;

  /// Penugasan yang perjalanannya sedang berjalan.
  List<DriverTask> get perjalananBerjalan =>
      _tasks.where((DriverTask t) => t.sedangBerjalan).toList(growable: false);

  /// Penugasan terbaru, dipakai bagian "Penugasan Terbaru".
  ///
  /// Hanya yang belum selesai, supaya bagian ini tidak bercampur dengan
  /// riwayat.
  List<DriverTask> get terbaru {
    final List<DriverTask> belumSelesai = _tasks
        .where((DriverTask t) => !t.riwayat && !t.ditolak)
        .toList(growable: false);
    return belumSelesai.take(3).toList(growable: false);
  }

  /// Riwayat singkat Driver: tugas yang sudah selesai.
  List<DriverTask> get riwayat =>
      _tasks.where((DriverTask t) => t.riwayat).toList(growable: false);

  /// True kalau Driver belum punya penugasan sama sekali.
  bool get kosong => _loaded && _tasks.isEmpty;

  /// Pengajuan pengisian untuk satu penugasan; null kalau belum ada.
  FillingRequest? requestOf(String kdPeminjaman) {
    for (final FillingRequest r in _requests) {
      if (r.kdPeminjaman == kdPeminjaman) {
        return r;
      }
    }
    return null;
  }

  /// Tahap kerja Driver untuk [task], dihitung dari data nyata.
  ///
  /// Urutannya: selesai -> sedang berjalan -> Driver belum menerima ->
  /// belum ada pengajuan pengisian -> pengajuan menunggu -> pengajuan
  /// disetujui -> siap berangkat.
  DriverTaskStage stageOf(DriverTask task) {
    if (task.riwayat) {
      return DriverTaskStage.selesai;
    }
    if (task.sedangBerjalan) {
      return DriverTaskStage.sedangBerjalan;
    }

    // Admin sudah menyetujui, tetapi Driver belum menerima penugasannya.
    // Perjalanan belum boleh dimulai pada tahap ini.
    if (!task.accDriver) {
      return DriverTaskStage.menungguPersetujuanDriver;
    }

    if (!task.bolehDikerjakan) {
      // Peminjaman belum disetujui Admin, jadi bukan pekerjaan Driver dulu.
      return DriverTaskStage.menungguPersetujuanDriver;
    }

    final FillingRequest? request = requestOf(task.kdPeminjaman);
    if (request == null) {
      return DriverTaskStage.perluPengisian;
    }
    if (request.ditolak) {
      // Pengajuan ditolak, Driver harus mengajukan ulang.
      return DriverTaskStage.perluPengisian;
    }
    if (request.status == FillingRequestStatus.selesai) {
      // Pengisian sudah diwujudkan. Kalau perjalanannya masih berjalan, ini
      // tahapnya sedang berjalan; kalau sudah tertutup, sudah selesai.
      return task.sedangBerjalan
          ? DriverTaskStage.sedangBerjalan
          : DriverTaskStage.selesai;
    }
    if (request.disetujui) {
      return DriverTaskStage.siapBerangkat;
    }
    return DriverTaskStage.menungguPersetujuanPengisian;
  }

  /// True kalau Driver boleh memulai perjalanan untuk [task].
  ///
  /// Syaratnya: peminjaman disetujui Admin, Driver sudah menerima
  /// penugasannya, dan perjalanan belum berjalan.
  ///
  /// Pengajuan pengisian BBM/daya bersifat opsional — Driver boleh memulai
  /// perjalanan tanpa mengisinya terlebih dahulu.
  bool bolehMulaiPerjalanan(DriverTask task) {
    final DriverTaskStage tahap = stageOf(task);
    return tahap == DriverTaskStage.siapBerangkat ||
        tahap == DriverTaskStage.perluPengisian;
  }

  /// True kalau Driver boleh menerima penugasannya sekarang.
  bool bolehMenerima(DriverTask task) =>
      task.bolehDikerjakan && !task.accDriver && !task.riwayat;

  /// Menerima penugasan lalu memuat ulang data.
  ///
  /// Kalau backend belum mendukung aksinya, persetujuan ini disimpan di
  /// perangkat supaya alur Driver tetap bisa jalan. Data di perangkat
  /// ditandai supaya antarmuka bisa memberi tahu.
  Future<String?> acceptTask(DriverTask task) async {
    if (_serverBelumSiap) {
      await _simpanLokal(task.kdPeminjaman, <String, dynamic>{
        'acc_driver': true,
      });
      await load(kdDriver: _kdDriver, paksa: true);
      return null;
    }

    final DataResult<String?> hasil = await _fuelingService.acceptTask(
      kdPeminjaman: task.kdPeminjaman,
      kdDriver: task.kdDriver,
      kdUser: _kdUser ?? '',
    );

    if (hasil.isError) {
      if (_endpointBelumAda(hasil.errorMessage)) {
        _serverBelumSiap = true;
        await _simpanLokal(task.kdPeminjaman, <String, dynamic>{
          'acc_driver': true,
        });
        await load(kdDriver: _kdDriver, paksa: true);
        return null;
      }
      return hasil.errorMessage ?? 'Gagal menerima penugasan.';
    }

    await load(kdDriver: _kdDriver, paksa: true);
    return null;
  }

  /// True kalau pesan error menunjukkan endpoint-nya memang belum ada.
  ///
  /// Backend yang belum mendukung aksi Driver akan menjawab 404 atau gagal
  /// dijangkau. Keduanya berarti hal yang sama: aksinya belum tersedia.
  static bool _endpointBelumAda(String? pesan) {
    if (pesan == null || pesan.isEmpty) {
      return false;
    }
    final String teks = pesan.toLowerCase();
    return teks.contains('endpoint api tidak ditemukan') ||
        teks.contains('gagal menghubungi server') ||
        teks.contains('tidak bisa terhubung') ||
        teks.contains('server tidak merespons');
  }

  /// Menyimpan satu bagian progres Driver di perangkat.
  ///
  /// Data lama untuk peminjaman yang sama tidak hilang, jadi bagian yang
  /// sudah ada tetap utuh.
  Future<void> _simpanLokal(
    String kdPeminjaman,
    Map<String, dynamic> baru,
  ) async {
    final Map<String, dynamic> lokal = await DriverTaskLocalStore.baca();
    final Object? lama = lokal[kdPeminjaman];
    final Map<String, dynamic> gabung = lama is Map<String, dynamic>
        ? <String, dynamic>{...lama, ...baru}
        : <String, dynamic>{...baru};
    await DriverTaskLocalStore.simpan(kdPeminjaman, gabung);
  }

  /// Memuat ulang penugasan dan status pengajuan secara diam-diam tanpa
  /// memunculkan indikator loading maupun menghapus data lama saat gagal.
  Future<void> refreshDiamDiam({
    String? kdDriver,
    String? kdUser,
    String? nama,
    String? noTelp,
  }) => load(
    kdDriver: kdDriver ?? _kdDriver,
    kdUser: kdUser ?? _kdUser,
    nama: nama ?? _nama,
    noTelp: noTelp ?? _noTelp,
    paksa: true,
    diamDiam: true,
  );

  /// Mengambil penugasan dan pengajuan pengisian milik driver ini.
  ///
  /// Kode driver dipakai untuk menyaring penugasan, jadi harusnya kode milik
  /// akun yang sedang login. Kalau backend tidak mengirimnya, kode itu dicari
  /// lewat `driver.php?kd_user=...`. Kalau tetap tidak ketemu, state
  /// `akunBelumTerhubung` menjadi true supaya halaman bisa menampilkan
  /// keterangan yang jelas, bukan "Belum Ada Penugasan" yang menyesatkan.
  ///
  /// Bila [diamDiam] bernilai true, pembaruan berjalan di latar belakang tanpa
  /// menyalakan indikator loading dan hanya memberi tahu UI bila ada perubahan
  /// data (misalnya pengajuan baru saja disetujui Admin).
  Future<void> load({
    String? kdDriver,
    String? kdUser,
    String? nama,
    String? noTelp,
    bool paksa = false,
    bool diamDiam = false,
  }) async {
    if (_loading || _refreshingDiamDiam) {
      return;
    }

    // Pemanggil boleh tidak mengirim `kdUser` — misalnya halaman detail
    // penugasan yang hanya memuat ulang status terbarunya. Ketiadaan ini
    // dianggap "tidak berubah", supaya identitas akun tidak hilang dan
    // muat ulang tidak perlu dijalankan berulang tanpa sebab.
    final bool kdUserSama =
        kdUser == null || kdUser.isEmpty || kdUser == _kdUser;
    if (_loaded && !paksa && kdDriver == _kdDriver && kdUserSama) {
      return;
    }

    final String? snapshotSebelum =
        (diamDiam && _loaded) ? _snapshotKey(_tasks, _requests) : null;

    if (diamDiam) {
      _refreshingDiamDiam = true;
    } else {
      _loading = true;
      _error = null;
      _akunBelumTerhubung = false;
    }

    // Identitas akun disimpan, jadi muat ulang berikutnya tetap bisa
    // menyelesaikan kode driver walau pemanggil tidak mengirimkannya lagi.
    // `kdUser` juga disimpan, karena aksi berikutnya — menerima penugasan —
    // wajib menyertakan `kd_user` yang benar ke backend. Kalau kolom ini
    // ikut dikosongkan oleh muat ulang tanpa identitas, server menolak
    // dengan pesan "Akun ini tidak tertaut ke driver tersebut."
    if (nama != null && nama.isNotEmpty) {
      _nama = nama;
    }
    if (noTelp != null && noTelp.isNotEmpty) {
      _noTelp = noTelp;
    }
    if (kdUserSama && kdUser != null && kdUser.isNotEmpty) {
      _kdUser = kdUser;
    }

    final String kode = await _selesaikanKodeDriver(
      kdDriver,
      _kdUser,
      nama: _nama,
      noTelp: _noTelp,
    );

    if (kode.isEmpty) {
      if (diamDiam) {
        _refreshingDiamDiam = false;
        return;
      }
      _kdDriver = null;
      // Akun login belum terhubung ke `dt_driver`. Penugasan yang ada
      // milik driver lain, jadi sengaja tidak ditampilkan.
      _tasks = const <DriverTask>[];
      _requests = const <FillingRequest>[];
      _loading = false;
      _loaded = true;
      _akunBelumTerhubung = true;
      _error = null;
      notifyListeners();
      return;
    }

    _kdDriver = kode;

    final DataResult<List<DriverTask>> hasilTask = await _taskService
        .loadMyTasks(kdDriver: kode);

    if (hasilTask.isError) {
      if (diamDiam) {
        _refreshingDiamDiam = false;
        return;
      }
      _loading = false;
      _loaded = true;
      _error = hasilTask.errorMessage ?? 'Gagal memuat penugasan.';
      notifyListeners();
      return;
    }

    final DataResult<List<FillingRequest>> hasilRequest = await _fuelingService
        .loadMyRequests(kdDriver: kode);

    if (diamDiam && hasilRequest.isError && _requests.isNotEmpty) {
      // Jangan hapus daftar pengajuan yang sudah tampil hanya karena gagal sesaat.
      _refreshingDiamDiam = false;
      return;
    }

    _tasks = hasilTask.data ?? const <DriverTask>[];
    _requests = hasilRequest.data ?? _requests;
    if (!diamDiam && hasilRequest.isError) {
      _requests = const <FillingRequest>[];
    }

    // Backend yang belum mendukung aksi Driver membuat pemanggilan daftar
    // pengajuan gagal. Keadaan ini tidak dianggap error fatal: penugasan tetap
    // ditampilkan, dan progres Driver disimpan di perangkat.
    _serverBelumSiap = hasilRequest.isError;

    await _gabungProgresLokal();

    // Kalau server sekarang sudah mendukung aksinya, kirim pengajuan yang
    // tadinya tertunda di perangkat supaya tidak jadi jalan buntu.
    if (!_serverBelumSiap) {
      await _kirimYangTertunda();
    }

    if (diamDiam) {
      _refreshingDiamDiam = false;
      final bool baruPertama = snapshotSebelum == null;
      _loaded = true;
      final String snapshotSesudah = _snapshotKey(_tasks, _requests);
      if (baruPertama || snapshotSesudah != snapshotSebelum) {
        notifyListeners();
      }
      return;
    }

    _loading = false;
    _loaded = true;
    _error = null;
    notifyListeners();
  }

  static String _snapshotKey(
    List<DriverTask> tasks,
    List<FillingRequest> requests,
  ) {
    final String t = tasks
        .map(
          (DriverTask x) =>
              '${x.kdPeminjaman}:${x.statusKode.name}:${x.accDriver}:${x.perjalanan?.status.name ?? ""}',
        )
        .join(';');
    final String r = requests
        .map(
          (FillingRequest x) =>
              '${x.kdPengisian}:${x.kdPeminjaman}:${x.status.name}:${x.punyaFotoStruk}:${x.catatanAdmin ?? ""}',
        )
        .join(';');
    return '$t||$r';
  }

  /// Mengirim pengajuan yang tadinya hanya tersimpan di perangkat.
  ///
  /// Saat backend belum mendukung aksi Driver, pengajuan disimpan di perangkat
  /// supaya tidak hilang. Begitu backend siap, pengajuan itu dikirimkan
  /// supaya Admin bisa melihat dan memutuskannya.
  Future<void> _kirimYangTertunda() async {
    final Map<String, dynamic> lokal = await DriverTaskLocalStore.baca();
    if (lokal.isEmpty) {
      return;
    }

    for (final MapEntry<String, dynamic> entry in lokal.entries) {
      final Object? data = entry.value;
      if (data is! Map<String, dynamic>) {
        continue;
      }
      if (data['belum_terkirim'] != true) {
        continue;
      }

      final Object? mentah = data['request'];
      if (mentah is! Map<String, dynamic>) {
        continue;
      }

      final FillingRequest request = FillingRequest.fromJson(mentah);
      final DataResult<FillingRequest> hasil = await _fuelingService
          .submitRequest(request: request, kdUser: _kdUser ?? '');

      if (hasil.isError) {
        continue;
      }

      // Sudah terkirim, tandai supaya tidak dikirim ulang.
      await _simpanLokal(entry.key, <String, dynamic>{
        'request': request.toJson(),
        'belum_terkirim': false,
      });
    }

    await _gabungProgresLokal();
  }

  /// Menggabungkan progres Driver yang tersimpan di perangkat ke data server.
  ///
  /// Server tetap jadi sumber kebenaran. Progres lokal hanya dipakai untuk
  /// bagian yang belum tersimpan di server, dan ditandai supaya antarmuka
  /// bisa memberi tahu.
  Future<void> _gabungProgresLokal() async {
    final Map<String, dynamic> lokal = await DriverTaskLocalStore.baca();
    if (lokal.isEmpty) {
      _adaProgresLokal = false;
      return;
    }

    final List<DriverTask> tugas = <DriverTask>[];
    final List<FillingRequest> requests = List<FillingRequest>.from(_requests);

    for (final DriverTask task in _tasks) {
      final Object? data = lokal[task.kdPeminjaman];
      if (data is! Map<String, dynamic>) {
        tugas.add(task);
        continue;
      }

      _adaProgresLokal = true;

      // Persetujuan Driver.
      final bool accDriver = task.accDriver || data['acc_driver'] == true;

      // Perjalanan yang sudah dimulai di perangkat.
      DriverTrip? perjalanan = task.perjalanan;
      if (data['mulai'] == true &&
          perjalanan == null &&
          task.statusKode == LoanStatusKode.disetujui) {
        perjalanan = DriverTrip(
          kdPerjalanan: 'LOKAL-${task.kdPeminjaman}',
          status: TripStatus.berjalan,
          kmAwal: _angkaLokal(data['km_awal']),
        );
      }
      if (data['selesai'] == true) {
        perjalanan = DriverTrip(
          kdPerjalanan:
              perjalanan?.kdPerjalanan ?? 'LOKAL-${task.kdPeminjaman}',
          status: TripStatus.selesai,
          kmAwal: _angkaLokal(data['km_awal']),
          kmAkhir: _angkaLokal(data['km_akhir']),
        );
      }

      tugas.add(task.copyWith(accDriver: accDriver, perjalanan: perjalanan));

      // Pengajuan pengisian yang tersimpan di perangkat.
      if (data['request'] is Map<String, dynamic>) {
        final FillingRequest request = FillingRequest.fromJson(
          data['request'] as Map<String, dynamic>,
        );
        final bool sudahAda = requests.any(
          (FillingRequest r) => r.kdPeminjaman == task.kdPeminjaman,
        );
        if (!sudahAda) {
          requests.add(request);
        }
      }

      final Object? lokalStruk = data['foto_struk'];
      if (lokalStruk is String && lokalStruk.isNotEmpty) {
        final int idx = requests.indexWhere(
          (FillingRequest r) => r.kdPeminjaman == task.kdPeminjaman,
        );
        if (idx != -1 && !requests[idx].punyaFotoStruk) {
          requests[idx] = requests[idx].copyWith(fotoStruk: lokalStruk);
        }
      }
    }

    _tasks = tugas;
    _requests = requests;
  }

  static double? _angkaLokal(Object? value) {
    if (value == null) {
      return null;
    }
    return double.tryParse('$value'.trim());
  }

  /// Menentukan kode driver milik akun yang sedang login.
  ///
  /// Mengembalikan string kosong kalau akunnya belum tertaut ke
  /// `dt_driver`.
  Future<String> _selesaikanKodeDriver(
    String? kdDriver,
    String? kdUser, {
    String? nama,
    String? noTelp,
  }) async {
    final String dariLogin = (kdDriver ?? '').trim();
    if (dariLogin.isNotEmpty) {
      return dariLogin;
    }

    final DriverService driverService = ApiDriverService.create();
    final DataResult<String> hasil = await driverService.resolveMyDriverCode(
      kdDriver: kdDriver,
      kdUser: kdUser,
      nama: nama,
      noTelp: noTelp,
    );

    if (hasil.isError) {
      _error = hasil.errorMessage ?? 'Gagal memuat data driver.';
      return '';
    }

    return (hasil.data ?? '').trim();
  }

  /// Kode user akun yang sedang login; dipakai untuk mencari kode driver.
  String? _kdUser;

  /// Mengirim pengajuan pengisian lalu memuat ulang datanya.
  ///
  /// Mengembalikan true kalau pengajuannya berhasil disimpan.
  Future<bool> kirimRequest(FillingRequest request) async {
    final DataResult<FillingRequest> hasil = await submitRequest(request);
    return !hasil.isError;
  }

  /// Mengirim pengisian energi (BBM/listrik) mandiri oleh Driver (tanpa penugasan Admin).
  Future<DataResult<FillingRequest>> submitSelfServiceFueling({
    required String kdKendaraan,
    required String kdBbm,
    required double liter,
    double? km,
    double? indikator,
    String? catatan,
    String? foto,
    int? hargaPerLiter,
    EnergyKind energi = EnergyKind.bbm,
    String? kdTarif,
    double? kwh,
  }) async {
    final String driverCode = _kdDriver ?? '';
    final String userCode = _kdUser ?? '';

    final DataResult<FillingRequest> hasil = await _fuelingService
        .submitSelfServiceFueling(
          kdDriver: driverCode,
          kdKendaraan: kdKendaraan,
          kdBbm: kdBbm,
          liter: liter,
          kdUser: userCode,
          km: km,
          indikator: indikator,
          catatan: catatan,
          foto: foto,
          hargaPerLiter: hargaPerLiter,
          energi: energi,
          kdTarif: kdTarif,
          kwh: kwh,
        );

    if (hasil.isSuccess) {
      await load(kdDriver: _kdDriver, paksa: true);
    }

    return hasil;
  }

  /// Menyimpan pengajuan pengisian lalu memuat ulang datanya.
  ///
  /// Status pengajuan ikut dihitung ulang setelah server mengonfirmasi,
  /// supaya tahap tugas di Beranda langsung berubah tanpa perlu keluar-masuk
  /// halaman.
  Future<DataResult<FillingRequest>> submitRequest(
    FillingRequest request,
  ) async {
    if (_serverBelumSiap) {
      // Backend belum mendukung pengajuan: disimpan di perangkat supaya data
      // Driver tidak hilang, dan ditandai supaya bisa dikirim otomatis
      // begitu backend siap.
      await _simpanLokal(request.kdPeminjaman, <String, dynamic>{
        'request': request.toJson(),
        'belum_terkirim': true,
      });
      await load(kdDriver: _kdDriver, paksa: true);
      return DataResult.success(request);
    }

    final DataResult<FillingRequest> hasil = await _fuelingService
        .submitRequest(request: request, kdUser: _kdUser ?? '');

    if (!hasil.isError) {
      _error = null;
      await load(kdDriver: _kdDriver, paksa: true);
    } else {
      _error = hasil.errorMessage;
      notifyListeners();
    }

    return hasil;
  }

  /// Menandai perjalanan [task] berjalan di server, lalu memuat ulang data.
  Future<String?> startTrip(DriverTask task) async {
    if (_serverBelumSiap) {
      await _simpanLokal(task.kdPeminjaman, <String, dynamic>{'mulai': true});
      await load(kdDriver: _kdDriver, paksa: true);
      return null;
    }

    final DataResult<String?> hasil = await _fuelingService.startTrip(
      kdPeminjaman: task.kdPeminjaman,
      kdDriver: task.kdDriver,
    );

    if (hasil.isError) {
      if (_endpointBelumAda(hasil.errorMessage)) {
        _serverBelumSiap = true;
        await _simpanLokal(task.kdPeminjaman, <String, dynamic>{'mulai': true});
        await load(kdDriver: _kdDriver, paksa: true);
        return null;
      }
      return hasil.errorMessage ?? 'Gagal memulai perjalanan.';
    }

    await load(kdDriver: _kdDriver, paksa: true);
    return null;
  }

  /// Menyimpan bukti struk untuk pengajuan yang sudah disetujui.
  Future<String?> saveReceipt({
    DriverTask? task,
    FillingRequest? request,
    required String fotoStruk,
  }) async {
    final String kdPeminjaman =
        (task?.kdPeminjaman ?? request?.kdPeminjaman ?? '').trim();
    final String kdPengisian = (request?.kdPengisian ?? '').trim();
    final String kdDriver =
        (task?.kdDriver ?? request?.kdDriver ?? _kdDriver ?? '').trim();

    if (_serverBelumSiap) {
      if (kdPeminjaman.isNotEmpty) {
        await _simpanLokal(kdPeminjaman, <String, dynamic>{
          'foto_struk': fotoStruk,
        });
      }
      if (_kdDriver != null && _kdDriver!.isNotEmpty) {
        await load(kdDriver: _kdDriver, paksa: true);
      }
      _tandaiStrukDiMemori(
        kdPeminjaman: kdPeminjaman,
        kdPengisian: kdPengisian,
        fotoStruk: fotoStruk,
      );
      return null;
    }

    final hasil = await _fuelingService.saveReceipt(
      kdPeminjaman: kdPeminjaman,
      kdPengisian: kdPengisian.isEmpty ? null : kdPengisian,
      kdDriver: kdDriver,
      fotoStruk: fotoStruk,
    );
    if (hasil.isError) {
      final bool aksiBelumAda = (hasil.errorMessage ?? '')
          .toLowerCase()
          .contains('belum mendukung simpan_struk');
      if ((_endpointBelumAda(hasil.errorMessage) || aksiBelumAda) &&
          kdPeminjaman.isNotEmpty) {
        if (_endpointBelumAda(hasil.errorMessage)) {
          _serverBelumSiap = true;
        }
        await _simpanLokal(kdPeminjaman, <String, dynamic>{
          'foto_struk': fotoStruk,
        });
        if (_kdDriver != null && _kdDriver!.isNotEmpty) {
          await load(kdDriver: _kdDriver, paksa: true);
        }
        _tandaiStrukDiMemori(
          kdPeminjaman: kdPeminjaman,
          kdPengisian: kdPengisian,
          fotoStruk: fotoStruk,
        );
        return null;
      }
      return hasil.errorMessage ?? 'Gagal menyimpan bukti struk.';
    }

    if (_kdDriver != null && _kdDriver!.isNotEmpty) {
      await load(kdDriver: _kdDriver, paksa: true);
    }
    _tandaiStrukDiMemori(
      kdPeminjaman: kdPeminjaman,
      kdPengisian: kdPengisian,
      fotoStruk: fotoStruk,
    );
    return null;
  }

  void _tandaiStrukDiMemori({
    required String kdPeminjaman,
    required String kdPengisian,
    required String fotoStruk,
  }) {
    bool berubah = false;
    final List<FillingRequest> diperbarui = <FillingRequest>[];
    for (final FillingRequest r in _requests) {
      final bool cocokPengisian =
          kdPengisian.isNotEmpty && r.kdPengisian == kdPengisian;
      final bool cocokPeminjaman =
          kdPeminjaman.isNotEmpty && r.kdPeminjaman == kdPeminjaman;
      if ((cocokPengisian || cocokPeminjaman) && !r.punyaFotoStruk) {
        diperbarui.add(
          r.copyWith(
            fotoStruk: fotoStruk,
            status: r.isMandiri ? FillingRequestStatus.selesai : r.status,
          ),
        );
        berubah = true;
      } else {
        diperbarui.add(r);
      }
    }
    if (berubah) {
      _requests = diperbarui;
      notifyListeners();
    }
  }

  /// Menyelesaikan perjalanan [task] di server, lalu memuat ulang data.
  Future<String?> completeTrip({
    required DriverTask task,
    required double kmAwal,
    required double kmAkhir,
    required String tanggal,
    required String jam,
    String keterangan = '',
    String? fotoStruk,
  }) async {
    if (_serverBelumSiap) {
      await _simpanLokal(task.kdPeminjaman, <String, dynamic>{
        'selesai': true,
        'km_awal': kmAwal,
        'km_akhir': kmAkhir,
      });
      await load(kdDriver: _kdDriver, paksa: true);
      return null;
    }

    final DataResult<String?> hasil = await _fuelingService.completeTrip(
      kdPeminjaman: task.kdPeminjaman,
      kdDriver: task.kdDriver,
      kmAwal: kmAwal,
      kmAkhir: kmAkhir,
      tanggal: tanggal,
      jam: jam,
      keterangan: keterangan,
      fotoStruk: fotoStruk,
    );

    if (hasil.isError) {
      if (_endpointBelumAda(hasil.errorMessage)) {
        _serverBelumSiap = true;
        await _simpanLokal(task.kdPeminjaman, <String, dynamic>{
          'selesai': true,
          'km_awal': kmAwal,
          'km_akhir': kmAkhir,
        });
        await load(kdDriver: _kdDriver, paksa: true);
        return null;
      }
      return hasil.errorMessage ?? 'Gagal menyelesaikan perjalanan.';
    }

    await load(kdDriver: _kdDriver, paksa: true);
    return null;
  }

  /// Mengisi state tanpa server; dipakai widget test.
  ///
  /// Dipanggil dengan `setForTest` supaya test bisa memeriksa tahap tugas
  /// tanpa harus menyiapkan HTTP.
  void setForTest({
    List<DriverTask> tasks = const <DriverTask>[],
    List<FillingRequest> requests = const <FillingRequest>[],
    String? kdDriver,
  }) {
    _tasks = tasks;
    _requests = requests;
    if (kdDriver != null) {
      _kdDriver = kdDriver;
    }
    _loading = false;
    _loaded = true;
    _error = null;
    notifyListeners();
  }

  /// Menghapus cache supaya halaman berikutnya memuat data terbaru.
  void invalidate() {
    _loaded = false;
    _tasks = const <DriverTask>[];
    _requests = const <FillingRequest>[];
    _error = null;
  }
}

class DriverTaskStateScope extends InheritedNotifier<DriverTaskState> {
  const DriverTaskStateScope({
    super.key,
    required DriverTaskState state,
    required super.child,
  }) : super(notifier: state);

  static DriverTaskState of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<DriverTaskStateScope>();
    assert(scope != null, 'DriverTaskStateScope tidak ditemukan pada context.');
    return scope!.notifier!;
  }

  /// Versi nullable supaya halaman boleh dibuka tanpa scope.
  static DriverTaskState? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<DriverTaskStateScope>()
      ?.notifier;
}
