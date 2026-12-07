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
import 'queue_page.dart';

/// Form Input Daya Listrik.
///
/// Mirror dari Input BBM: golongan dan tarif per kWh diambil dari
/// master `dt_tarif_listrik`, lalu disimpan ke `dt_transaksi_charging`.
/// Perjalanan ikut tertutup kalau transaksi berhasil.
///
/// Seluruh isian bersifat opsional: user boleh mengisi daya listrik dan
/// bukti fotonya, atau mengosongkan semuanya sehingga tombol Simpan hanya
/// menutup perjalanan tanpa membuat transaksi pengisian.
class ChargingInputPage extends StatefulWidget {
  const ChargingInputPage({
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

  /// Kendaraan yang diisi daya listriknya.
  final Vehicle? vehicle;

  /// Data peminjaman yang perjalanannya ikut tertutup.
  final UserLoan? loan;

  /// Sumber data transaksi; kalau null dipakai service HTTP.
  final FuelService? service;

  /// Sumber master tarif listrik; kalau null diambil dari server.
  final ReferenceService? referenceService;

  /// Sumber penutupan perjalanan untuk mode tanpa data listrik; kalau null
  /// dipakai service HTTP yang menutup perjalanan lewat `transaksi_bbm.php`.
  final TripCompletionService? tripService;

  /// Kilometer akhir, disimpan ke `dt_perjalanan.km_akhir`.
  final int? initialKm;

  /// Kilometer awal, disimpan ke `dt_perjalanan.km_awal`.
  final int? kmAwal;

  /// Nomor peminjaman yang ditutup.
  final String? kdPeminjaman;

  @override
  State<ChargingInputPage> createState() => _ChargingInputPageState();
}

class _ChargingInputPageState extends State<ChargingInputPage> {
  static const Color _primaryBlue = Color(0xFF0B75D1);
  static const Color _borderColor = Color(0xFFDCE1E6);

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

  /// Master yang sudah termuat; dipakai lagi saat menyimpan.
  EnergyReference? _referenceCache;

  /// True selama transaksi disimpan ke server.
  bool _isSaving = false;

  /// True selama foto bukti sedang diunggah ke server.
  bool _mengunggah = false;

  /// Pesan error unggahan terakhir; null kalau tidak ada masalah.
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

  String _proofName = '';

  final _formKey = GlobalKey<FormState>();
  final _kwhController = TextEditingController();
  late final TextEditingController _priceController;
  late final TextEditingController _totalController;

  /// Indeks tarif terpilih; -1 kalau master belum termuat.
  int _tarifIndex = -1;

  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _priceController = TextEditingController();
    _totalController = TextEditingController();
    _kwhController.addListener(_updateTotal);
    _priceController.addListener(_updateTotal);

    _referenceFuture = _referenceService.load();
  }

  @override
  void dispose() {
    _kwhController
      ..removeListener(_updateTotal)
      ..dispose();
    _priceController
      ..removeListener(_updateTotal)
      ..dispose();
    _totalController.dispose();
    super.dispose();
  }

  void _updateTotal() {
    final kwh = _kwhAngka;
    final harga = _hargaAngka;
    _totalController.text = _formatRupiah((kwh * harga).round());
  }

  /// kWh boleh pecahan, jadi titik dipakai sebagai pemisah desimal.
  double get _kwhAngka {
    final text = _kwhController.text.trim().replaceAll(',', '.');
    return double.tryParse(text) ?? 0;
  }

  int get _hargaAngka => int.tryParse(_priceController.text.trim()) ?? 0;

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

  void _pilihTarif(EnergyReference referensi) {
    if (_tarifIndex >= 0 || referensi.tarif.isEmpty) {
      return;
    }

    // Dipanggil dari builder FutureBuilder, jadi tidak boleh memakai
    // setState (build sedang berjalan).
    _tarifIndex = 0;
    _priceController.text = '${referensi.tarif.first.tarifPerKwh}';
    _updateTotal();
  }

  Future<void> _chooseTarif(EnergyReference referensi) async {
    final int? selected = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Pilih Golongan Listrik',
                  style: TextStyle(
                    color: Color(0xFF20252B),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            for (var index = 0; index < referensi.tarif.length; index++)
              ListTile(
                leading: Icon(
                  _tarifIndex == index
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  size: 18,
                  color: _tarifIndex == index
                      ? _primaryBlue
                      : const Color(0xFF7D8791),
                ),
                title: Text(
                  referensi.tarif[index].golongan,
                  style: const TextStyle(
                    color: Color(0xFF20252B),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  'Rp ${referensi.tarif[index].tarifPerKwh} / kWh',
                  style: const TextStyle(color: Color(0xFF77818B), fontSize: 9),
                ),
                onTap: () => Navigator.of(sheetContext).pop(index),
              ),
          ],
        ),
      ),
    );

    if (selected == null || !mounted) {
      return;
    }

    setState(() {
      _tarifIndex = selected;
      _priceController.text = '${referensi.tarif[selected].tarifPerKwh}';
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

  /// Mengunggah bukti; `dt_transaksi_charging` tidak punya kolom foto,
  /// jadi nama file ikut disimpan di keterangan transaksi.
  ///
  /// Foto sudah lolos pemeriksaan waktu dipilih ([periksaFotoBuktiData]),
  /// jadi di sini tinggal dikirim dari byte-nya — cara yang sama berlaku
  /// di HP maupun web. Kalau unggahan gagal, foto tetap tampil sebagai
  /// preview dan statusnya jadi "gagal" — tidak pernah ada pesan sukses
  /// sebelum server benar-benar menerima berkasnya.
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
      kdPeminjaman: _nomorPeminjaman,
      jenis: 'bukti_listrik',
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

  TarifListrikOption? get _selectedTarif {
    final referensi = _referenceCache;
    if (referensi == null || _tarifIndex < 0) {
      return null;
    }
    if (_tarifIndex >= referensi.tarif.length) {
      return null;
    }
    return referensi.tarif[_tarifIndex];
  }

  String get _keterangan {
    final tujuan = widget.loan?.tujuanLabel ?? '';
    final gol = _selectedTarif?.golongan ?? 'Listrik';
    final bukti = _proofName;

    var teks = 'Pengisian Daya Listrik $gol';
    if (tujuan.isNotEmpty && tujuan != '-') {
      teks += ' di $tujuan';
    }
    if (bukti.isNotEmpty) {
      teks += ' (bukti: $bukti)';
    }

    return teks;
  }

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

    // kWh bersifat opsional: kosong berarti user memang tidak mengisi daya
    // listrik selama perjalanan, jadi yang disimpan hanya perjalanannya —
    // tanpa transaksi dan tanpa angka kWh karangan.
    final String teksKwh = _kwhController.text.trim();
    final bool isiListrik = teksKwh.isNotEmpty;
    final double kwh = _kwhAngka;

    if (isiListrik &&
        (_tarifIndex < 0 || _tarifIndex >= referensi.tarif.length)) {
      _notify(
        referensi.adaTarif
            ? 'Pilih golongan listrik terlebih dahulu.'
            : 'Master tarif listrik belum tersedia. Kosongkan isian kWh '
                  'supaya perjalanan tetap bisa disimpan.',
      );
      return;
    }

    // Foto juga opsional, tapi kalau sudah dipilih dia harus benar-benar
    // tersimpan sebelum perjalanan disimpan. Gagal unggah tidak menghapus
    // isian user.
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

    if (isiListrik) {
      await _simpanListrik(vehicle, referensi, kwh);
    } else {
      await _simpanTanpaListrik(vehicle);
    }
  }

  /// Menyimpan transaksi daya listrik ketika user mengisi kWh.
  Future<void> _simpanListrik(
    Vehicle vehicle,
    EnergyReference referensi,
    double kwh,
  ) async {
    final result = await _service.saveCharging(
      vehicle: vehicle,
      kdTarif: referensi.tarif[_tarifIndex].kode,
      kwh: kwh,
      km: widget.initialKm ?? 0,
      tanggal: DateTime.now(),
      keterangan: _keterangan,
      // Nama file bukti unggahan, sama seperti pada form Input BBM.
      foto: _proofName,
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
      _notify(result.errorMessage ?? 'Gagal menyimpan pengisian listrik.');
      return;
    }

    await _tutupPerjalanan(
      result.data!.tanpaPeminjaman
          ? '${result.data!.kdCharging} tersimpan, tapi tidak ada peminjaman '
                'aktif untuk ditutup. Status kendaraan belum berubah.'
          : 'Pengisian Daya Listrik tersimpan: ${result.data!.kdCharging}'
                ' • ${result.data!.peminjamanDitutup} selesai, kendaraan '
                '${result.data!.kendaraanStatus ?? 'dikembalikan'}',
    );
  }

  /// Menutup perjalanan saja ketika user tidak mengisi daya listrik.
  ///
  /// Tidak ada baris `dt_transaksi_charging` yang dibuat dan tidak ada kWh
  /// karangan yang dikirim: cukup flag `selesai` beserta kilometer.
  Future<void> _simpanTanpaListrik(Vehicle vehicle) async {
    final hasil = await _tripService.selesaikanPerjalanan(
      kdKendaraan: vehicle.code,
      kdPeminjaman: _nomorPeminjaman.isEmpty ? null : _nomorPeminjaman,
      kmAkhir: widget.initialKm ?? 0,
      kmAwal: widget.kmAwal,
      keterangan: 'Perjalanan selesai tanpa pengisian daya listrik',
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
          'Input Daya Listrik',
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
                      _referenceCache = referensi;
                      _pilihTarif(referensi);

                      return _form(vehicle, referensi);
                    },
                  );
                },
              ),
      ),
    );
  }

  Widget _form(Vehicle vehicle, EnergyReference referensi) {
    final selected = _selectedTarif;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ChargingVehicleCard(vehicle: vehicle),
            const SizedBox(height: 14),
            const _ChargingLabel('Tanggal Pengisian'),
            const SizedBox(height: 6),
            _ReadOnlyField(
              value: _tanggalIndo(DateTime.now()),
              icon: Icons.calendar_today_outlined,
            ),
            const SizedBox(height: 12),
            const _ChargingLabel('Lokasi Pengisian'),
            const SizedBox(height: 6),
            _ReadOnlyField(
              value: widget.loan?.tujuanLabel ?? '-',
              icon: Icons.place_outlined,
            ),
            const SizedBox(height: 12),
            const _ChargingLabel('Golongan Listrik'),
            const SizedBox(height: 6),
            if (!referensi.adaTarif)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF4E5),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFFFD8A8)),
                ),
                child: const Text(
                  'Master tarif listrik (dt_tarif_listrik) belum berisi data. '
                  'Isi dulu di phpMyAdmin supaya pengisian listrik bisa disimpan.',
                  style: TextStyle(color: Color(0xFF8A5A00), fontSize: 8.5),
                ),
              )
            else
              GestureDetector(
                onTap: () => _chooseTarif(referensi),
                child: _ReadOnlyField(
                  value: selected == null
                      ? 'Pilih golongan listrik'
                      : '${selected.golongan} (Rp ${selected.tarifPerKwh} / kWh)',
                  icon: Icons.bolt_outlined,
                  showChevron: true,
                ),
              ),
            const SizedBox(height: 12),
            const _ChargingLabel('Jumlah kWh'),
            const SizedBox(height: 6),
            TextFormField(
              controller: _kwhController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: _decoration(suffixText: 'kWh'),
              validator: (value) {
                final teks = (value ?? '').trim();
                if (teks.isEmpty) {
                  // Opsional: user boleh sama sekali tidak mengisi listrik.
                  return null;
                }
                final kwh = double.tryParse(teks.replaceAll(',', '.'));
                if (kwh == null || kwh <= 0) {
                  return 'Jumlah kWh harus angka lebih dari 0';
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
                      const _ChargingLabel('Tarif Per kWh'),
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
                      const _ChargingLabel('Total Biaya'),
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
            const _ChargingLabel('Upload Bukti'),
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
                // perjalanan tetap bisa ditutup tanpa data daya listrik.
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

class _ChargingVehicleCard extends StatelessWidget {
  const _ChargingVehicleCard({required this.vehicle});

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
              errorBuilder: (context, error, stackTrace) =>
                  const Icon(Icons.bolt, color: Color(0xFF0B75D1), size: 28),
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

class _ChargingLabel extends StatelessWidget {
  const _ChargingLabel(this.label);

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

class _ReadOnlyField extends StatelessWidget {
  const _ReadOnlyField({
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
