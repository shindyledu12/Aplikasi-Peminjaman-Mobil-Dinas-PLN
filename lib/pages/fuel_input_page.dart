import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:image_picker/image_picker.dart';

import '../models/user_loan.dart';
import '../models/vehicle.dart';
import '../services/api_fuel_service.dart';
import '../services/api_reference_service.dart';
import '../services/api_trip_completion_service.dart';
import '../services/data_result.dart';
import '../state/auth_state.dart';
import '../state/loan_state.dart';
import '../utils/foto_bukti.dart';
import '../utils/lingkungan.dart';
import '../widgets/async_state_builder.dart';
import 'fuel_type_selection_page.dart';
import 'queue_page.dart';

/// Form Input BBM.
///
/// Kode dan harga jenis BBM diambil dari master `dt_bbm` lewat
/// `referensi.php`, bukan daftar yang ditulis di dalam aplikasi, sehingga
/// pilihan di form selalu sama dengan yang tersimpan di database.
///
/// Seluruh isian bersifat opsional: user boleh mengisi BBM dan bukti
/// fotonya, atau mengosongkan semuanya sehingga tombol Simpan hanya menutup
/// perjalanan tanpa membuat transaksi pengisian.
class FuelInputPage extends StatefulWidget {
  const FuelInputPage({
    super.key,
    this.vehicle,
    this.loan,
    this.service,
    this.referenceService,
    this.tripService,
    this.initialKm,
    this.kmAwal,
    this.kdPeminjaman,
  });

  /// Kendaraan yang diisi BBM-nya; diambil dari peminjaman yang sedang
  /// ditutup.
  final Vehicle? vehicle;

  /// Data peminjaman yang perjalanannya ikut tertutup.
  final UserLoan? loan;

  /// Sumber data transaksi; kalau null dipakai service HTTP.
  final FuelService? service;

  /// Sumber master jenis BBM; kalau null diambil dari server.
  final ReferenceService? referenceService;

  /// Sumber penutupan perjalanan untuk mode tanpa data BBM; kalau null
  /// dipakai service HTTP yang menutup perjalanan lewat `transaksi_bbm.php`.
  final TripCompletionService? tripService;

  /// Kilometer akhir, disimpan ke `dt_transaksi_bbm.km`.
  final int? initialKm;

  /// Kilometer awal, disimpan ke `dt_perjalanan.km_awal`.
  final int? kmAwal;

  /// Nomor peminjaman yang ditutup; dipakai sebagai cadangan kalau [loan]
  /// tidak ada.
  final String? kdPeminjaman;

  @override
  State<FuelInputPage> createState() => _FuelInputPageState();
}

class _FuelInputPageState extends State<FuelInputPage> {
  static const Color _primaryBlue = Color(0xFF0B75D1);
  static const Color _borderColor = Color(0xFFDCE1E6);

  // Service yang dipakai; bisa diganti lewat widget untuk test.
  FuelService get _service =>
      widget.service ?? (_cachedService ??= ApiFuelService.create());
  FuelService? _cachedService;

  ReferenceService get _referenceService =>
      widget.referenceService ??
      (_cachedReference ??= ApiReferenceService.create());
  ReferenceService? _cachedReference;

  TripCompletionService get _tripService =>
      widget.tripService ??
      (_cachedTripService ??= ApiTripCompletionService.create());
  TripCompletionService? _cachedTripService;

  late Future<DataResult<EnergyReference>> _referenceFuture;

  /// True selama transaksi disimpan ke server.
  bool _isSaving = false;

  /// True selama foto bukti sedang diunggah ke server.
  bool _mengunggah = false;

  /// Pesan error unggahan terakhir; null kalau tidak ada masalah.
  ///
  /// Foto yang gagal diunggah tidak dihapus, hanya statusnya yang berubah
  /// jadi gagal, supaya user bisa mencoba lagi tanpa memilih ulang.
  String? _galatUnggah;

  /// Isi foto bukti yang sudah dipilih dan lolos pemeriksaan, kalau ada.
  ///
  /// Disimpan sebagai byte supaya pratinjau dan unggahan bisa berjalan di
  /// HP maupun web. `dart:io` (dipakai `Image.file`) tidak tersedia di web,
  /// sehingga membuat aplikasi langsung crash begitu foto dipilih.
  Uint8List? _proofFoto;

  /// Nama berkas yang dikirim saat mengunggah; ekstensinya mengikuti isi
  /// berkas sesuai yang diterima `upload.php`.
  String _proofNamaFile = '';

  /// Nama file bukti di server setelah unggahan berhasil.
  String _proofName = '';

  final _formKey = GlobalKey<FormState>();
  final _litersController = TextEditingController();
  late final TextEditingController _priceController;
  late final TextEditingController _totalController;

  /// Indeks jenis BBM terpilih; -1 kalau master belum termuat.
  int _fuelIndex = -1;

  /// Dipakai untuk memilih foto bukti dari galeri atau kamera.
  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _priceController = TextEditingController();
    _totalController = TextEditingController();
    _litersController.addListener(_updateTotal);
    _priceController.addListener(_updateTotal);

    _referenceFuture = _referenceService.load();
  }

  @override
  void dispose() {
    _litersController
      ..removeListener(_updateTotal)
      ..dispose();
    _priceController
      ..removeListener(_updateTotal)
      ..dispose();
    _totalController.dispose();
    super.dispose();
  }

  void _updateTotal() {
    final literText = _litersController.text.trim().replaceAll(',', '.');
    final liter = double.tryParse(literText) ?? 0;
    final hargaText = _priceController.text.trim().replaceAll(',', '.');
    final harga = double.tryParse(hargaText) ?? 0;
    _totalController.text = _formatRupiah((liter * harga).round());
  }

  String _formatRupiah(int value) {
    final digits = value.toString();
    final buffer = StringBuffer();
    for (var index = 0; index < digits.length; index++) {
      if (index > 0 && (digits.length - index) % 3 == 0) {
        buffer.write('.');
      }
      buffer.write(digits[index]);
    }
    return 'Rp ${buffer.toString()}';
  }

  /// Menerapkan pilihan jenis BBM dari server ke form.
  ///
  /// Harga per liter ikut diisi dari master supaya total biaya benar
  /// sejak awal, dan user tetap boleh menyesuaikan kalau perlu.
  void _pilihBbm(EnergyReference referensi) {
    if (_fuelIndex >= 0 || referensi.bbm.isEmpty) {
      return;
    }

    // Dipanggil dari builder FutureBuilder, jadi tidak boleh memakai
    // setState (build sedang berjalan).
    _fuelIndex = 0;
    _priceController.text = '${referensi.bbm.first.harga}';
    _updateTotal();
  }

  Future<void> _chooseFuelType(EnergyReference referensi) async {
    final int? selected = await Navigator.of(context).push<int>(
      MaterialPageRoute<int>(
        builder: (_) => FuelTypeSelectionPage(
          options: referensi.bbm,
          selectedIndex: _fuelIndex,
          liters: int.tryParse(_litersController.text.trim()) ?? 0,
        ),
      ),
    );

    if (selected == null || !mounted) {
      return;
    }

    setState(() {
      _fuelIndex = selected;
      _priceController.text = '${referensi.bbm[selected].harga}';
      _updateTotal();
    });
  }

  /// Memilih foto bukti dari galeri atau kamera, lalu langsung mengunggahnya.
  ///
  /// Galeri/kamera dan unggahan dipisah di sini: gagal membuka galeri
  /// berarti masalah perangkat, sementara gagal unggah ditangani oleh
  /// [_uploadProof] dengan pesannya sendiri.
  Future<void> _pickProof() async {
    if (_isSaving || _mengunggah) {
      return;
    }

    final ImageSource? source = await _chooseSource();
    if (source == null || !mounted) {
      return;
    }

    XFile? picked;
    try {
      picked = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
    } on Object {
      if (mounted) {
        _notify('Tidak bisa membuka galeri atau kamera pada perangkat ini.');
      }
      return;
    }

    if (picked == null || !mounted) {
      return;
    }

    // Isinya dibaca lewat XFile supaya langkah berikutnya sama di HP dan
    // web; jalur `dart:io` sengaja tidak dipakai karena tidak ada di web.
    final Uint8List isi;
    try {
      isi = await picked.readAsBytes();
    } on Object {
      if (mounted) {
        _notify('Foto tidak bisa dibaca. Pilih ulang foto.');
      }
      return;
    }

    if (!mounted) {
      return;
    }

    final FotoBukti cek = periksaFotoBuktiData(
      isi,
      namaAsli: picked.name,
      path: picked.path,
    );

    if (!cek.siap) {
      // Fotonya tidak dicoba ke server; hanya ditolak dengan pesan jelas.
      _notify(cek.pesan ?? 'Foto tidak bisa dipakai. Pilih foto lain.');
      return;
    }

    setState(() {
      _proofFoto = cek.bytes;
      _proofNamaFile = cek.namaFile ?? '';
      _proofName = '';
      _galatUnggah = null;
      _mengunggah = true;
    });

    await _uploadProof();
  }

  /// Mengulang unggahan foto yang sudah dipilih, misalnya setelah gagal
  /// karena jaringan. Tidak membuka galeri lagi.
  Future<void> _ulangUnggah() => _uploadProof();

  /// Melepas foto bukti supaya perjalanan tetap bisa disimpan tanpa foto.
  void _hapusFoto() {
    if (_isSaving) {
      return;
    }

    setState(() {
      _proofFoto = null;
      _proofNamaFile = '';
      _proofName = '';
      _galatUnggah = null;
      _mengunggah = false;
    });
  }

  /// Membuka pilihan sumber foto: kamera, atau keterangan kamera tidak
  /// tersedia di browser desktop, lalu galeri (lihat [kameraTersedia]).
  Future<ImageSource?> _chooseSource() async {
    return showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (kameraTersedia())
              ListTile(
                leading: const Icon(
                  Icons.photo_camera_outlined,
                  size: 20,
                  color: Color(0xFF0B75D1),
                ),
                title: const Text('Ambil Foto', style: TextStyle(fontSize: 11)),
                onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
              )
            else
              const ListTile(
                key: ValueKey('kamera_tidak_tersedia'),
                enabled: false,
                leading: Icon(
                  Icons.photo_camera_outlined,
                  size: 20,
                  color: Colors.grey,
                ),
                title: Text(
                  'Kamera tidak tersedia di browser desktop',
                  style: TextStyle(fontSize: 11, color: Colors.grey),
                ),
                subtitle: Text(
                  'Pilih foto dari galeri.',
                  style: TextStyle(fontSize: 10, color: Colors.grey),
                ),
              ),
            ListTile(
              leading: const Icon(
                Icons.photo_library_outlined,
                size: 20,
                color: Color(0xFF0B75D1),
              ),
              title: const Text(
                'Pilih dari Galeri',
                style: TextStyle(fontSize: 11),
              ),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
  }

  /// Mengunggah foto bukti yang sudah dipilih, lalu menyimpan nama filenya.
  ///
  /// Foto sudah lolos pemeriksaan waktu dipilih ([periksaFotoBuktiData]),
  /// jadi di sini tinggal dikirim dari byte-nya — cara yang sama berlaku
  /// di HP maupun web. Kalau unggahan gagal, foto tetap tampil sebagai
  /// preview dan statusnya jadi "gagal" — tidak pernah ada pesan sukses
  /// yang muncul sebelum server benar-benar menerima berkasnya.
  Future<void> _uploadProof() async {
    final isi = _proofFoto;
    if (isi == null || _isSaving) {
      return;
    }

    if (!_mengunggah) {
      setState(() {
        _mengunggah = true;
        _galatUnggah = null;
      });
    }

    final result = await _service.uploadProof(
      bytes: isi,
      filename: _proofNamaFile,
      kdUser: AuthStateScope.maybeOf(context)?.kdUser ?? '',
      kdPeminjaman: widget.kdPeminjaman ?? _nomorPeminjaman,
    );

    if (!mounted) {
      return;
    }

    final bool sukses =
        result.isSuccess &&
        result.data != null &&
        result.data!.namaFile.isNotEmpty;

    setState(() {
      _mengunggah = false;
      _proofName = sukses ? result.data!.namaFile : '';
      _galatUnggah = sukses
          ? null
          : (result.errorMessage ?? 'Gagal mengunggah bukti.');
    });

    if (!sukses) {
      _notify(_galatUnggah ?? 'Gagal mengunggah bukti.');
    }
  }

  String get _nomorPeminjaman =>
      widget.kdPeminjaman ?? widget.loan?.kdPeminjaman ?? '';

  /// Keterangan transaksi, diisi dari tujuan peminjaman supaya tidak ada
  /// nama lokasi yang ditulis di dalam aplikasi.
  String get _keterangan {
    final tujuan = widget.loan?.tujuanLabel ?? '';
    final selected = _selectedBbm;

    if (tujuan.isEmpty || tujuan == '-') {
      return 'Pengisian ${selected?.nama ?? 'BBM'}';
    }

    return 'Pengisian ${selected?.nama ?? 'BBM'} di $tujuan';
  }

  BbmOption? get _selectedBbm {
    final referensi = _referenceCache;
    if (referensi == null || _fuelIndex < 0) {
      return null;
    }
    if (_fuelIndex >= referensi.bbm.length) {
      return null;
    }
    return referensi.bbm[_fuelIndex];
  }

  /// Master yang sudah termuat; null selama masih memuat.
  EnergyReference? _referenceCache;

  Future<void> _save(EnergyReference referensi) async {
    // Guard kedua selain tombol yang dinonaktifkan: mencegah Simpan
    // dipanggil dua kali dalam satu frame (tidak ada data dobel).
    if (_isSaving) {
      return;
    }

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final vehicle = widget.vehicle ?? widget.loan?.vehicle;
    if (vehicle == null) {
      _notify('Data kendaraan tidak ditemukan.');
      return;
    }

    // Liter bersifat opsional: kosong berarti user memang tidak mengisi BBM
    // selama perjalanan, jadi yang disimpan hanya perjalanannya — tanpa
    // transaksi dan tanpa angka BBM karangan.
    final String teksLiter = _litersController.text.trim();
    final bool isiBbm = teksLiter.isNotEmpty;
    final int liter = int.tryParse(teksLiter) ?? 0;

    if (isiBbm && (_fuelIndex < 0 || _fuelIndex >= referensi.bbm.length)) {
      _notify(
        referensi.adaBbm
            ? 'Pilih jenis BBM terlebih dahulu.'
            : 'Master jenis BBM belum tersedia. Kosongkan isian liter '
                  'supaya perjalanan tetap bisa disimpan.',
      );
      return;
    }

    // Foto juga opsional, tapi kalau sudah dipilih dia harus benar-benar
    // tersimpan sebelum perjalanan disimpan, supaya buktinya tidak hilang
    // diam-diam. Gagal unggah di sini tidak menghapus isian user.
    if (_proofFoto != null && _proofName.isEmpty) {
      if (_mengunggah) {
        _notify('Foto masih diunggah. Tunggu sebentar lalu tekan Simpan lagi.');
        return;
      }

      await _uploadProof();
      if (!mounted) {
        return;
      }

      if (_proofName.isEmpty) {
        _notify(
          'Foto bukti belum tersimpan: '
          '${_galatUnggah ?? 'unggahan gagal'}. Coba lagi atau hapus '
          'fotonya; isian Anda tidak hilang.',
        );
        return;
      }
    }

    setState(() {
      _isSaving = true;
    });

    if (isiBbm) {
      await _simpanBbm(vehicle, referensi, liter);
    } else {
      await _simpanTanpaBbm(vehicle);
    }
  }

  /// Menyimpan transaksi BBM ketika user mengisi liter dan jenis BBM.
  Future<void> _simpanBbm(
    Vehicle vehicle,
    EnergyReference referensi,
    int liter,
  ) async {
    final harga = int.tryParse(_priceController.text.trim()) ?? 0;
    final bbm = referensi.bbm[_fuelIndex];

    final result = await _service.saveFuel(
      vehicle: vehicle,
      // Kode master ikut dikirim, bukan angka urutan di aplikasi, supaya
      // `dt_transaksi_bbm.kd_bbm` benar-benar menunjuk `dt_bbm`.
      kdBbm: bbm.kode,
      liter: liter,
      hargaPerLiter: harga,
      km: widget.initialKm ?? 0,
      tanggal: DateTime.now(),
      keterangan: _keterangan,
      foto: _proofName,
      // Pengisian BBM sekaligus menutup perjalanan dan mengembalikan kendaraan.
      selesaiPerjalanan: true,
      kdPeminjaman: _nomorPeminjaman.isEmpty ? null : _nomorPeminjaman,
      kmAwal: widget.kmAwal,
    );

    if (!mounted) {
      return;
    }

    setState(() {
      _isSaving = false;
    });

    if (result.isError || result.data == null) {
      // Isian user dibiarkan apa adanya supaya tidak perlu mengetik ulang.
      _notify(result.errorMessage ?? 'Gagal menyimpan pengisian BBM.');
      return;
    }

    await _tutupPerjalanan(
      result.data!.tanpaPeminjaman
          // Transaksi tersimpan tapi tidak ada peminjaman aktif yang bisa
          // ditutup. User harus tahu, karena sebelumnya halaman ini selalu
          // bilang "tersimpan" walau perjalanannya belum selesai.
          ? '${result.data!.kdTransaksi} tersimpan, tapi tidak ada peminjaman '
                'aktif untuk ditutup. Status kendaraan belum berubah.'
          : 'Pengisian BBM tersimpan: ${result.data!.kdTransaksi}'
                ' • ${result.data!.peminjamanDitutup} selesai, kendaraan '
                '${result.data!.kendaraanStatus ?? 'dikembalikan'}',
    );
  }

  /// Menutup perjalanan saja ketika user tidak mengisi BBM sama sekali.
  ///
  /// Request ini tidak menyertakan `liter`, `kd_bbm`, maupun foto, sehingga
  /// backend tidak membuat baris `dt_transaksi_bbm` — perjalanan ditutup
  /// berdasarkan flag `selesai` dan kilometer yang dicatat di form.
  Future<void> _simpanTanpaBbm(Vehicle vehicle) async {
    final hasil = await _tripService.selesaikanPerjalanan(
      kdKendaraan: vehicle.code,
      kdPeminjaman: _nomorPeminjaman.isEmpty ? null : _nomorPeminjaman,
      kmAkhir: widget.initialKm ?? 0,
      kmAwal: widget.kmAwal,
      keterangan: 'Perjalanan selesai tanpa pengisian BBM',
    );

    if (!mounted) {
      return;
    }

    setState(() {
      _isSaving = false;
    });

    if (hasil.isError) {
      _notify(hasil.errorMessage ?? 'Gagal menyimpan perjalanan.');
      return;
    }

    await _tutupPerjalanan(hasil.data ?? 'Perjalanan berhasil diselesaikan.');
  }

  /// Menandai perjalanan selesai di state, memuat ulang data server, lalu
  /// kembali ke Antrean Saya dengan pesan [pesan].
  ///
  /// Dipanggil setelah server mengonfirmasi penyimpanan, jadi notifikasi
  /// sukses tidak pernah muncul sebelum data benar-benar tersimpan.
  Future<void> _tutupPerjalanan(String pesan) async {
    final LoanState loanState = LoanStateScope.of(context);
    loanState.completeTrip();

    // Server sudah mengembalikan kendaraan ke status Tersedia; muat ulang
    // ringkasan dan Antrean Saya supaya ikut terupdate.
    await loanState.refreshAfterTrip(
      kdUser: AuthStateScope.maybeOf(context)?.kdUser ?? '',
    );

    if (!mounted) {
      return;
    }

    _notify(pesan);
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const QueuePage()),
      (route) => false,
    );
  }

  String get _statusUnggah {
    if (_mengunggah) {
      return 'Mengunggah...';
    }
    if (_proofName.isNotEmpty) {
      return 'Bukti tersimpan di server';
    }
    if (_galatUnggah != null) {
      return 'Gagal mengunggah — ketuk untuk coba lagi';
    }
    return 'Foto terpilih';
  }

  Color get _warnaStatusUnggah {
    if (_mengunggah) {
      return const Color(0xFF0B75D1);
    }
    if (_proofName.isNotEmpty) {
      return const Color(0xFF16813B);
    }
    if (_galatUnggah != null) {
      return const Color(0xFFC92A2A);
    }
    return const Color(0xFF65707A);
  }

  void _notify(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// Tanggal hari ini, mis. "06 Okt 2026".
  static String _tanggalIndo(DateTime value) {
    const List<String> bulan = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];

    return '${value.day} ${bulan[value.month - 1]} ${value.year}';
  }

  @override
  Widget build(BuildContext context) {
    final vehicle = widget.vehicle ?? widget.loan?.vehicle;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: _primaryBlue,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leading: IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back, size: 20),
          color: Colors.white,
          tooltip: 'Kembali',
        ),
        title: const Text(
          'Input BBM',
          style: TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: vehicle == null
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Data kendaraan tidak ditemukan.',
                    style: TextStyle(color: Color(0xFF65707A), fontSize: 10),
                  ),
                ),
              )
            : FutureBuilder<DataResult<EnergyReference>>(
                future: _referenceFuture,
                builder: (context, snapshot) {
                  final result =
                      snapshot.connectionState == ConnectionState.done
                      ? snapshot.data!
                      : const DataResult<EnergyReference>.loading();

                  return AsyncStateBuilder<EnergyReference>(
                    result: result,
                    onRetry: () {
                      setState(() {
                        _referenceFuture = _referenceService.load();
                      });
                    },
                    builder: (context, referensi) {
                      // Master dipakai ulang di [_save], jadi disimpan di
                      // state supaya tidak ikut ter-build ulang.
                      _referenceCache = referensi;
                      _pilihBbm(referensi);

                      return _form(vehicle, referensi);
                    },
                  );
                },
              ),
      ),
    );
  }

  Widget _form(Vehicle vehicle, EnergyReference referensi) {
    final selected = _selectedBbm;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _FuelVehicleCard(vehicle: vehicle),
            const SizedBox(height: 14),
            const _FuelLabel('Tanggal Pengisian'),
            const SizedBox(height: 6),
            _ReadOnlyFuelField(
              value: _tanggalIndo(DateTime.now()),
              icon: Icons.calendar_today_outlined,
            ),
            const SizedBox(height: 12),
            const _FuelLabel('Lokasi Pengisian'),
            const SizedBox(height: 6),
            _ReadOnlyFuelField(
              value: widget.loan?.tujuanLabel ?? '-',
              icon: Icons.place_outlined,
            ),
            const SizedBox(height: 12),
            const _FuelLabel('Jenis BBM'),
            const SizedBox(height: 6),
            if (!referensi.adaBbm)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF4E5),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFFFD8A8)),
                ),
                child: const Text(
                  'Master jenis BBM (dt_bbm) belum berisi data. '
                  'Isi dulu di phpMyAdmin.',
                  style: TextStyle(color: Color(0xFF8A5A00), fontSize: 8.5),
                ),
              )
            else
              GestureDetector(
                onTap: () => _chooseFuelType(referensi),
                child: _ReadOnlyFuelField(
                  value: selected == null
                      ? 'Pilih jenis BBM'
                      : '${selected.nama} (${_formatRupiah(selected.harga)} / L)',
                  icon: Icons.local_gas_station_outlined,
                  showChevron: true,
                ),
              ),
            const SizedBox(height: 12),
            const _FuelLabel('Jumlah Liter'),
            const SizedBox(height: 6),
            TextFormField(
              controller: _litersController,
              keyboardType: TextInputType.number,
              decoration: _decoration(suffixText: 'L'),
              validator: (value) {
                final teks = (value ?? '').trim();
                if (teks.isEmpty) {
                  // Opsional: user boleh sama sekali tidak mengisi BBM.
                  return null;
                }
                final liter = int.tryParse(teks);
                if (liter == null || liter <= 0) {
                  return 'Jumlah liter harus angka lebih dari 0';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const _FuelLabel('Harga Per Liter'),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _priceController,
                        keyboardType: TextInputType.number,
                        decoration: _decoration(prefixText: 'Rp '),
                        onChanged: (_) => _updateTotal(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const _FuelLabel('Total Biaya'),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _totalController,
                        readOnly: true,
                        decoration: _decoration(prefixText: 'Rp '),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const _FuelLabel('Upload Bukti'),
            const SizedBox(height: 6),
            Stack(
              clipBehavior: Clip.none,
              children: [
                GestureDetector(
                  onTap: _isSaving || _mengunggah
                      ? null
                      : (_proofFoto != null && _galatUnggah != null)
                      ? _ulangUnggah
                      : _pickProof,
                  child: Container(
                    height: 76,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _proofFoto != null && _galatUnggah != null
                            ? const Color(0xFFF3B0B0)
                            : _borderColor,
                      ),
                    ),
                    child: _proofFoto == null
                        ? const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.cloud_upload_outlined,
                                size: 18,
                                color: Color(0xFF7D8791),
                              ),
                              SizedBox(width: 6),
                              Text(
                                'Upload bukti (opsional)',
                                style: TextStyle(
                                  color: Color(0xFF7D8791),
                                  fontSize: 8,
                                ),
                              ),
                            ],
                          )
                        : Row(
                            children: [
                              // Preview foto sebelum disimpan, jadi user bisa
                              // memastikan foto yang dipilih memang benar.
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: Image.memory(
                                  _proofFoto!,
                                  width: 58,
                                  height: 58,
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stack) =>
                                      Container(
                                        width: 58,
                                        height: 58,
                                        color: const Color(0xFFEEF2F5),
                                        child: const Icon(
                                          Icons.broken_image_outlined,
                                          size: 18,
                                          color: Color(0xFF7D8791),
                                        ),
                                      ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      _statusUnggah,
                                      style: TextStyle(
                                        color: _warnaStatusUnggah,
                                        fontSize: 8,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    if ((_galatUnggah ?? _proofName)
                                        .isNotEmpty) ...[
                                      const SizedBox(height: 3),
                                      Text(
                                        _galatUnggah ?? _proofName,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Color(0xFF65707A),
                                          fontSize: 7.5,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              Icon(
                                _mengunggah
                                    ? Icons.hourglass_top_outlined
                                    : _proofName.isNotEmpty
                                    ? Icons.check_circle_outline
                                    : Icons.cloud_off_outlined,
                                size: 16,
                                color: _warnaStatusUnggah,
                              ),
                            ],
                          ),
                  ),
                ),
                if (_proofFoto != null && !_mengunggah)
                  Positioned(
                    top: 4,
                    right: 4,
                    child: GestureDetector(
                      onTap: _hapusFoto,
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(color: _borderColor),
                        ),
                        child: const Icon(
                          Icons.close,
                          size: 11,
                          color: Color(0xFF65707A),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: 44,
              child: ElevatedButton(
                // Tombol tetap aktif walau seluruh isian dan foto kosong:
                // perjalanan tetap bisa ditutup tanpa data BBM.
                onPressed: (_isSaving || _mengunggah)
                    ? null
                    : () => _save(referensi),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _primaryBlue,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: const Color(0xFF9EC3E6),
                  elevation: 0,
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                child: _isSaving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Simpan'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FuelVehicleCard extends StatelessWidget {
  const _FuelVehicleCard({required this.vehicle});

  final Vehicle vehicle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: const Color(0xFFDCE1E6)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 74,
            height: 50,
            child: Image.asset(
              vehicle.imageAsset,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.high,
              errorBuilder: (context, error, stackTrace) => Icon(
                vehicle.type.name == 'motor'
                    ? Icons.two_wheeler
                    : Icons.directions_car,
                color: const Color(0xFF0B75D1),
                size: 28,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${vehicle.name} - ${vehicle.code}',
                  style: const TextStyle(
                    color: Color(0xFF20252B),
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  vehicle.plateNumber,
                  style: const TextStyle(color: Color(0xFF65707A), fontSize: 8),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FuelLabel extends StatelessWidget {
  const _FuelLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: const TextStyle(
        color: Color(0xFF20252B),
        fontSize: 9,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _ReadOnlyFuelField extends StatelessWidget {
  const _ReadOnlyFuelField({
    required this.value,
    required this.icon,
    this.showChevron = false,
  });

  final String value;
  final IconData icon;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: _decoration(prefixIcon: icon),
      child: Row(
        children: [
          Expanded(
            child: Text(
              value,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 9),
            ),
          ),
          if (showChevron)
            const Icon(Icons.chevron_right, size: 18, color: Color(0xFF7D8791)),
        ],
      ),
    );
  }
}

InputDecoration _decoration({
  IconData? prefixIcon,
  String? prefixText,
  String? suffixText,
}) {
  return InputDecoration(
    prefixIcon: prefixIcon == null
        ? null
        : Icon(prefixIcon, size: 17, color: const Color(0xFF7D8791)),
    prefixText: prefixText,
    suffixText: suffixText,
    prefixStyle: const TextStyle(color: Color(0xFF65707A), fontSize: 9),
    suffixStyle: const TextStyle(color: Color(0xFF65707A), fontSize: 9),
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
    filled: true,
    fillColor: Colors.white,
    border: _border(),
    enabledBorder: _border(),
    focusedBorder: _border(color: const Color(0xFF0B75D1)),
  );
}

InputBorder _border({Color color = const Color(0xFFDCE1E6)}) {
  return OutlineInputBorder(
    borderRadius: BorderRadius.circular(8),
    borderSide: BorderSide(color: color),
  );
}
