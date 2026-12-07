import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/fueling_request.dart';
import '../models/user_loan.dart';
import '../models/vehicle.dart';
import '../services/api_fueling_request_service.dart';
import '../services/api_reference_service.dart';
import '../state/auth_state.dart';
import '../utils/constants.dart';
import '../utils/format_rupiah.dart';
import '../widgets/driver_ui.dart';
import '../widgets/photo_picker_field.dart';
import '../widgets/vehicle_photo.dart';

/// Form pengajuan pengisian BBM atau daya listrik untuk peminjaman tanpa
/// driver (motor), yang dijalankan user sendiri.
///
/// Susunannya mengikuti form Driver di `fueling_request_page.dart`:
/// informasi kendaraan, jenis pengajuan (BBM atau Daya Listrik), pilihan
/// jenis BBM beserta harga per liter, jumlah liter/kWh, ringkasan biaya
/// otomatis, foto indikator, dan tombol kirim ke Admin.
///
/// Pembedanya hanya identitas pengaju: peminjaman motor tidak punya
/// driver, jadi `kd_driver` sengaja dikosongkan dan seluruh pengajuan
/// dikirim lewat `kd_user`.
///
/// Harga dan tarif diambil dari master server (`dt_bbm` dan
/// `dt_tarif_listrik`), jadi tidak ada harga yang ditulis di dalam
/// aplikasi. Total biaya dihitung dari harga master itu dikalikan jumlah
/// yang diajukan.
class UserPengisianPage extends StatefulWidget {
  const UserPengisianPage({super.key, required this.loan});

  /// Peminjaman tanpa driver (motor) yang sudah disetujui Admin.
  final UserLoan loan;

  @override
  State<UserPengisianPage> createState() => _UserPengisianPageState();
}

class _UserPengisianPageState extends State<UserPengisianPage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _jumlahController = TextEditingController();
  final TextEditingController _indikatorController = TextEditingController();
  final TextEditingController _catatanController = TextEditingController();

  /// Jenis energi yang dipilih user.
  ///
  /// Awalnya mengikuti kendaraan (listrik kalau motornya bertipe listrik),
  /// tapi user boleh mengubahnya karena form menyediakan pilihan BBM dan
  /// Daya Listrik.
  late EnergyKind _energi;

  /// Master energi yang sudah dimuat dari server.
  EnergyReference? _referensi;

  /// Index jenis BBM yang dipilih; -1 kalau master belum termuat.
  int _bbmIndex = -1;

  /// Index tarif listrik yang dipilih; -1 kalau master belum termuat.
  int _tarifIndex = -1;

  XFile? _foto;
  bool _mengirim = false;
  String? _error;

  bool get _listrik => _energi == EnergyKind.listrik;

  /// Jenis BBM yang dipilih, kalau master sudah termuat.
  BbmOption? get _bbmTerpilih {
    final List<BbmOption> daftar = _referensi?.bbm ?? const <BbmOption>[];
    if (_bbmIndex < 0 || _bbmIndex >= daftar.length) {
      return null;
    }
    return daftar[_bbmIndex];
  }

  /// Tarif listrik yang dipilih, kalau master sudah termuat.
  TarifListrikOption? get _tarifTerpilih {
    final List<TarifListrikOption> daftar =
        _referensi?.tarif ?? const <TarifListrikOption>[];
    if (_tarifIndex < 0 || _tarifIndex >= daftar.length) {
      return null;
    }
    return daftar[_tarifIndex];
  }

  /// Harga satuan yang dipakai: per liter untuk BBM, per kWh untuk listrik.
  int get _hargaSatuan => _listrik
      ? (_tarifTerpilih?.tarifPerKwh ?? 0)
      : (_bbmTerpilih?.harga ?? 0);

  /// Jumlah yang sedang diisi user.
  double get _jumlah {
    final String text = _jumlahController.text.trim().replaceAll(',', '.');
    return double.tryParse(text) ?? 0;
  }

  /// Total estimasi biaya dari harga master dikali jumlah pengajuan.
  int get _total => (_hargaSatuan * _jumlah).round();

  @override
  void initState() {
    super.initState();
    // Motor listrik langsung memakai form daya; sisanya default BBM dan
    // user bebas menggantinya lewat pilihan jenis pengajuan.
    _energi =
        widget.loan.vehicle.type == VehicleType.motor &&
            widget.loan.vehicle.isElectric
        ? EnergyKind.listrik
        : EnergyKind.bbm;
    _jumlahController.addListener(_hitungUlang);

    _muatReferensi();
  }

  @override
  void dispose() {
    _jumlahController
      ..removeListener(_hitungUlang)
      ..dispose();
    _indikatorController.dispose();
    _catatanController.dispose();
    super.dispose();
  }

  /// Menghitung ulang ringkasan biaya setiap jumlah yang diketik berubah.
  void _hitungUlang() {
    if (mounted) {
      setState(() {});
    }
  }

  /// Memuat master jenis BBM dan tarif listrik dari server.
  Future<void> _muatReferensi() async {
    final DataResult<EnergyReference> hasil = await ApiReferenceService.create()
        .load();

    if (!mounted) {
      return;
    }

    if (hasil.isError) {
      setState(
        () => _error = hasil.errorMessage ?? 'Master energi gagal dimuat.',
      );
      return;
    }

    final EnergyReference referensi = hasil.data ?? EnergyReference.kosong;

    setState(() {
      _referensi = referensi;
      _bbmIndex = _cariBbmAwal(referensi);
      _tarifIndex = referensi.tarif.isEmpty ? -1 : 0;
    });
  }

  /// Memilih jenis BBM yang paling cocok dengan kendaraan user.
  ///
  /// Nilai di kendaraan lebih pendek, misalnya "Pertamax", sedangkan master
  /// memakai nama lengkap. Jadi pencocokan dilakukan pada awalan nama.
  int _cariBbmAwal(EnergyReference referensi) {
    if (referensi.bbm.isEmpty) {
      return -1;
    }

    final String jenisKendaraan = widget.loan.vehicle.fuelType.label.trim();
    if (jenisKendaraan.isEmpty) {
      return 0;
    }

    final String kunci = jenisKendaraan.toLowerCase();
    for (int i = 0; i < referensi.bbm.length; i++) {
      final String nama = referensi.bbm[i].nama.toLowerCase();
      if (nama.contains(kunci) || kunci.contains(nama)) {
        return i;
      }
    }

    return 0;
  }

  Future<void> _pilihFoto() async {
    final ImageSource? sumber = await _pilihSumber();
    if (sumber == null || !mounted) {
      return;
    }

    final ImagePicker picker = ImagePicker();
    final XFile? file = await picker.pickImage(source: sumber, maxWidth: 1600);
    if (file == null || !mounted) {
      return;
    }

    setState(() {
      _foto = file;
      _error = null;
    });
  }

  Future<ImageSource?> _pilihSumber() => showModalBottomSheet<ImageSource>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (BuildContext sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const SizedBox(height: AppSpacing.lg),
          const Text(
            'Foto Indikator',
            style: TextStyle(
              color: AppColors.textStrong,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          ListTile(
            onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
            leading: const Icon(
              Icons.photo_camera_outlined,
              size: 18,
              color: AppColors.primary,
            ),
            title: const Text(
              'Ambil Foto',
              style: TextStyle(
                color: AppColors.textStrong,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ListTile(
            onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
            leading: const Icon(
              Icons.photo_library_outlined,
              size: 18,
              color: AppColors.primary,
            ),
            title: const Text(
              'Pilih dari Galeri',
              style: TextStyle(
                color: AppColors.textStrong,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
        ],
      ),
    ),
  );

  Future<void> _kirim() async {
    setState(() => _error = null);

    if (widget.loan.isMobil) {
      setState(
        () => _error =
            'Pencatatan BBM/listrik mobil merupakan tanggung jawab driver.',
      );
      return;
    }

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    if (_referensi == null) {
      setState(() => _error = 'Master energi belum termuat. Coba lagi.');
      return;
    }

    if (_foto == null) {
      setState(() => _error = 'Foto indikator wajib diunggah');
      return;
    }

    // Kode user dibaca saat ini juga, bukan disimpan di state, supaya
    // pengajuan selalu terkait dengan akun yang sedang login.
    final String kdUser = AuthStateScope.maybeOf(context)?.kdUser ?? '';
    if (kdUser.trim().isEmpty) {
      setState(
        () => _error = 'Sesi pengguna tidak ditemukan. Silakan login ulang.',
      );
      return;
    }

    setState(() => _mengirim = true);

    // Foto diunggah lebih dulu ke server, lalu nama berkasnya ikut dikirim
    // bersama pengajuan. Jadi fotonya benar-benar ada di server dan bisa
    // dilihat Admin dari perangkat lain.
    final String? namaFoto = await _unggahFoto(kdUser);
    if (namaFoto == null) {
      if (!mounted) {
        return;
      }
      setState(() {
        _mengirim = false;
        _error = 'Foto gagal diunggah. Coba lagi.';
      });
      return;
    }

    final double jumlah = _jumlah;
    final double? indikator = double.tryParse(_indikatorController.text.trim());

    // Peminjaman motor tidak punya driver, jadi kdDriver sengaja dikosongkan;
    // server memvalidasi pengajuan lewat kd_user.
    final FillingRequest request = FillingRequest(
      kdPengisian: '',
      kdPeminjaman: widget.loan.kdPeminjaman,
      kdKendaraan: widget.loan.vehicle.code,
      kdDriver: '',
      energi: _energi,
      status: FillingRequestStatus.menunggu,
      kdBbm: _listrik ? '' : (_bbmTerpilih?.kode ?? ''),
      kdTarif: _listrik ? (_tarifTerpilih?.kode ?? '') : '',
      jenisBbm: _listrik ? '' : (_bbmTerpilih?.nama ?? ''),
      indikator: indikator,
      liter: _listrik ? null : jumlah,
      kwh: _listrik ? jumlah : null,
      catatan: _catatanController.text.trim(),
      fotoIndikator: namaFoto,
    );

    final DataResult<FillingRequest> hasil = await ApiFuelingRequestService
        .create()
        .submitRequest(request: request, kdUser: kdUser);

    if (!mounted) {
      return;
    }

    if (hasil.isError) {
      setState(() {
        _mengirim = false;
        _error = hasil.errorMessage ?? 'Pengajuan gagal dikirim.';
      });
      return;
    }

    // Kartu Antrean Saya memuat ulang peminjaman setelah halaman ini
    // ditutup, sehingga status pengisian "menunggu" langsung terlihat dan
    // tombol "Mulai Perjalanan" ikut menyesuaikan.
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Pengajuan pengisian dikirim, menunggu persetujuan Admin.',
        ),
      ),
    );
    Navigator.of(context).pop(true);
  }

  Future<String?> _unggahFoto(String kdUser) async {
    final XFile? file = _foto;
    if (file == null) {
      return null;
    }

    try {
      final List<int> bytes = await file.readAsBytes();

      final DataResult<String> hasil = await ApiFuelingRequestService.create()
          .uploadFoto(
            bytes: bytes,
            filename: file.name,
            kdUser: kdUser,
            kdPeminjaman: widget.loan.kdPeminjaman,
            jenis: 'indikator',
          );

      if (hasil.isError) {
        return null;
      }
      return hasil.data;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.loan.isMobil) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: const DriverAppBar(
          judul: 'Pencatatan BBM / Listrik',
        ),
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.pageHorizontal),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.info_outline,
                    size: 48,
                    color: AppColors.primary,
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Peminjaman Mobil',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textStrong,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Pencatatan BBM/listrik untuk kendaraan mobil merupakan tanggung jawab driver. '
                    'Peminjam tidak perlu mengisi form pengisian energi.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.textSubtle,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: const Text('Kembali'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: DriverAppBar(
        judul: _listrik
            ? 'Pengajuan Pengisian Daya Listrik'
            : 'Pengajuan Pengisian BBM',
      ),
      body: SafeArea(
        top: false,
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageHorizontal,
              AppSpacing.xl,
              AppSpacing.pageHorizontal,
              AppSpacing.pageBottom,
            ),
            children: <Widget>[
              const DriverCardTitle('Informasi Kendaraan'),
              const SizedBox(height: AppSpacing.md),
              _KartuKendaraan(loan: widget.loan),
              const SizedBox(height: AppSpacing.xl),
              DriverCard(
                anak: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const DriverCardTitle('Jenis Pengajuan'),
                    const SizedBox(height: AppSpacing.lg),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: _PilihJenis(
                            label: 'BBM',
                            ikon: Icons.local_gas_station_rounded,
                            aktif: !_listrik,
                            onTap: () => _gantiEnergi(EnergyKind.bbm),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: _PilihJenis(
                            label: 'Daya Listrik',
                            ikon: Icons.bolt_rounded,
                            aktif: _listrik,
                            onTap: () => _gantiEnergi(EnergyKind.listrik),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xl),

                    // Persentase indikator (sisa BBM atau daya baterai)
                    // sebelum perjalanan, dipakai Admin saat menilai
                    // pengajuan. Opsional supaya user tidak terhalang
                    // angka yang tidak pasti.
                    TextFormField(
                      controller: _indikatorController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Persentase indikator (%)',
                        hintText: 'mis. 40',
                        suffixText: '%',
                        prefixIcon: Icon(
                          _listrik
                              ? Icons.battery_charging_full_rounded
                              : Icons.local_gas_station_outlined,
                          size: 16,
                        ),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: AppSpacing.md,
                        ),
                        border: _border(),
                        enabledBorder: _border(),
                        focusedBorder: _border(fokus: true),
                        labelStyle: const TextStyle(fontSize: 9.5),
                        hintStyle: const TextStyle(fontSize: 9.5),
                      ),
                      validator: (String? value) {
                        final String teks = (value ?? '').trim();
                        if (teks.isEmpty) {
                          return null;
                        }
                        final double? angka = double.tryParse(teks);
                        if (angka == null || angka < 0 || angka > 100) {
                          return 'Nilai harus antara 0 dan 100';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    if (_listrik)
                      _PilihTarif(
                        referensi: _referensi,
                        index: _tarifIndex,
                        onUbah: _gantiTarif,
                      )
                    else
                      _PilihBbm(
                        referensi: _referensi,
                        index: _bbmIndex,
                        onUbah: _gantiBbm,
                      ),

                    const SizedBox(height: AppSpacing.xl),
                    TextFormField(
                      controller: _jumlahController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: _listrik ? 'Jumlah kWh' : 'Jumlah Liter (L)',
                        hintText: _listrik ? 'mis. 5' : 'mis. 2',
                        suffixText: _listrik ? 'kWh' : 'L',
                        helperText: _helperJumlah,
                        prefixIcon: Icon(
                          _listrik
                              ? Icons.bolt_rounded
                              : Icons.local_gas_station_rounded,
                          size: 16,
                        ),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: AppSpacing.md,
                        ),
                        border: _border(),
                        enabledBorder: _border(),
                        focusedBorder: _border(fokus: true),
                        labelStyle: const TextStyle(fontSize: 9.5),
                        hintStyle: const TextStyle(fontSize: 9.5),
                        helperStyle: const TextStyle(fontSize: 8),
                      ),
                      validator: (String? value) {
                        final String teks = (value ?? '').trim();
                        if (teks.isEmpty) {
                          return _listrik
                              ? 'Jumlah kWh wajib diisi'
                              : 'Jumlah liter wajib diisi';
                        }
                        final double? angka = double.tryParse(teks);
                        if (angka == null || angka <= 0) {
                          return 'Masukkan angka lebih besar dari nol';
                        }
                        return null;
                      },
                    ),

                    const SizedBox(height: AppSpacing.lg),
                    _RingkasanBiaya(
                      listrik: _listrik,
                      nama: _listrik
                          ? (_tarifTerpilih?.golongan ?? '-')
                          : (_bbmTerpilih?.nama ?? '-'),
                      harga: _hargaSatuan,
                      jumlah: _jumlah,
                      total: _total,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    _CatatanBiaya(listrik: _listrik),

                    const SizedBox(height: AppSpacing.lg),
                    TextFormField(
                      controller: _catatanController,
                      maxLines: 3,
                      decoration: InputDecoration(
                        labelText: 'Catatan (opsional)',
                        hintText: 'mis. untuk perjalanan dinas ke luar kota',
                        prefixIcon: const Icon(Icons.notes_rounded, size: 16),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: AppSpacing.md,
                        ),
                        border: _border(),
                        enabledBorder: _border(),
                        focusedBorder: _border(fokus: true),
                        labelStyle: const TextStyle(fontSize: 9.5),
                        hintStyle: const TextStyle(fontSize: 9.5),
                      ),
                    ),

                    const SizedBox(height: AppSpacing.xl),
                    const DriverCardTitle('Foto Indikator'),
                    const SizedBox(height: AppSpacing.sm),
                    const Text(
                      'Foto indikator wajib diisi',
                      style: TextStyle(
                        color: AppColors.danger,
                        fontSize: 8.5,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    PhotoPickerField(
                      file: _foto,
                      placeholderIcon: Icons.photo_camera_outlined,
                      placeholderTitle: 'Upload foto',
                      placeholderSubtitle: 'Ambil foto atau pilih dari galeri',
                      onTap: _pilihFoto,
                      tinggi: 120,
                      garisPutus: true,
                    ),
                    if (_error != null) ...<Widget>[
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        _error!,
                        style: const TextStyle(
                          color: AppColors.danger,
                          fontSize: 9,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.xxl),
                    DriverPrimaryButton(
                      label: 'Kirim ke Admin',
                      ikon: Icons.send_rounded,
                      busy: _mengirim,
                      onPressed: _kirim,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Keterangan di bawah kolom jumlah.
  String get _helperJumlah {
    if (_jumlah > 0 && _hargaSatuan > 0) {
      final String unit = _listrik ? 'kWh' : 'liter';
      final String formattedJumlah = _jumlah == _jumlah.roundToDouble()
          ? _jumlah.toInt().toString()
          : _jumlah.toString().replaceAll('.', ',');
      return 'Perhitungan: $formattedJumlah $unit × ${formatRupiahRp(_hargaSatuan)} = ${formatRupiahRp(_total)}';
    }
    return _listrik
        ? 'Masukkan jumlah kWh yang diajukan'
        : 'Masukkan jumlah liter yang diajukan';
  }

  void _gantiEnergi(EnergyKind energi) {
    setState(() => _energi = energi);
  }

  void _gantiBbm(int index) {
    setState(() => _bbmIndex = index);
  }

  void _gantiTarif(int index) {
    setState(() => _tarifIndex = index);
  }
}

/// Tepi kolom isian yang dipakai bersama oleh seluruh bagian form.
OutlineInputBorder _border({bool fokus = false}) => OutlineInputBorder(
  borderRadius: BorderRadius.circular(AppRadius.small),
  borderSide: BorderSide(
    color: fokus ? AppColors.primary : AppColors.border,
    width: fokus ? 1.4 : 1,
  ),
);

/// Kartu informasi kendaraan di atas form.
class _KartuKendaraan extends StatelessWidget {
  const _KartuKendaraan({required this.loan});

  final UserLoan loan;

  @override
  Widget build(BuildContext context) {
    final Vehicle vehicle = loan.vehicle;

    return DriverCard(
      anak: Row(
        children: <Widget>[
          SizedBox(
            width: 64,
            height: 46,
            child: VehiclePhoto(
              vehicle: vehicle,
              fallbackIcon: vehicle.type == VehicleType.motor
                  ? Icons.two_wheeler
                  : Icons.directions_car,
            ),
          ),
          const SizedBox(width: AppSpacing.xl),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  vehicle.plateNumber,
                  style: const TextStyle(
                    color: AppColors.textStrong,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  vehicle.name,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 8.5,
                  ),
                ),
              ],
            ),
          ),
          Icon(
            vehicle.type == VehicleType.motor
                ? Icons.two_wheeler
                : Icons.directions_car_rounded,
            color: AppColors.primary,
            size: 20,
          ),
        ],
      ),
    );
  }
}

/// Dropdown jenis BBM, lengkap dengan harga per liter dari master.
class _PilihBbm extends StatelessWidget {
  const _PilihBbm({
    required this.referensi,
    required this.index,
    required this.onUbah,
  });

  final EnergyReference? referensi;
  final int index;
  final ValueChanged<int> onUbah;

  @override
  Widget build(BuildContext context) {
    final List<BbmOption> daftar = referensi?.bbm ?? const <BbmOption>[];

    if (daftar.isEmpty) {
      return const _MasterKosong(
        pesan: 'Master jenis BBM (dt_bbm) belum tersedia.',
      );
    }

    final int terpilih = index >= 0 && index < daftar.length ? index : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const DriverCardTitle('Jenis BBM'),
        const SizedBox(height: AppSpacing.md),
        DropdownButtonFormField<int>(
          key: ValueKey<int>(terpilih),
          initialValue: terpilih,
          isExpanded: true,
          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
          items: <DropdownMenuItem<int>>[
            for (int i = 0; i < daftar.length; i++)
              DropdownMenuItem<int>(
                value: i,
                child: _BarisPilih(
                  ikon: Icons.local_gas_station_rounded,
                  nama: daftar[i].nama,
                  keterangan: '${formatRupiahRp(daftar[i].harga)} / liter',
                ),
              ),
          ],
          selectedItemBuilder: (BuildContext context) {
            return daftar.map<Widget>((BbmOption item) {
              return Row(
                children: <Widget>[
                  const Icon(
                    Icons.local_gas_station_rounded,
                    size: 16,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      '${item.nama} • ${formatRupiahRp(item.harga)} / liter',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textStrong,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              );
            }).toList();
          },
          onChanged: (int? nilai) {
            if (nilai != null) {
              onUbah(nilai);
            }
          },
          decoration: InputDecoration(
            filled: true,
            fillColor: Colors.white,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            border: _border(),
            enabledBorder: _border(),
            focusedBorder: _border(fokus: true),
          ),
        ),
      ],
    );
  }
}

/// Dropdown tarif listrik, lengkap dengan tarif per kWh dari master.
class _PilihTarif extends StatelessWidget {
  const _PilihTarif({
    required this.referensi,
    required this.index,
    required this.onUbah,
  });

  final EnergyReference? referensi;
  final int index;
  final ValueChanged<int> onUbah;

  @override
  Widget build(BuildContext context) {
    final List<TarifListrikOption> daftar =
        referensi?.tarif ?? const <TarifListrikOption>[];

    if (daftar.isEmpty) {
      return const _MasterKosong(
        pesan: 'Master tarif listrik (dt_tarif_listrik) belum tersedia.',
      );
    }

    final int terpilih = index >= 0 && index < daftar.length ? index : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const DriverCardTitle('Daya Listrik'),
        const SizedBox(height: AppSpacing.md),
        DropdownButtonFormField<int>(
          key: ValueKey<int>(terpilih),
          initialValue: terpilih,
          isExpanded: true,
          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
          items: <DropdownMenuItem<int>>[
            for (int i = 0; i < daftar.length; i++)
              DropdownMenuItem<int>(
                value: i,
                child: _BarisPilih(
                  ikon: Icons.bolt_rounded,
                  nama: daftar[i].golongan,
                  keterangan: '${formatRupiahRp(daftar[i].tarifPerKwh)} / kWh',
                ),
              ),
          ],
          selectedItemBuilder: (BuildContext context) {
            return daftar.map<Widget>((TarifListrikOption item) {
              return Row(
                children: <Widget>[
                  const Icon(
                    Icons.bolt_rounded,
                    size: 16,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      '${item.golongan} • ${formatRupiahRp(item.tarifPerKwh)} / kWh',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textStrong,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              );
            }).toList();
          },
          onChanged: (int? nilai) {
            if (nilai != null) {
              onUbah(nilai);
            }
          },
          decoration: InputDecoration(
            filled: true,
            fillColor: Colors.white,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            border: _border(),
            enabledBorder: _border(),
            focusedBorder: _border(fokus: true),
          ),
        ),
      ],
    );
  }
}

/// Isi satu baris dropdown: ikon, nama, dan keterangan harga.
class _BarisPilih extends StatelessWidget {
  const _BarisPilih({
    required this.ikon,
    required this.nama,
    required this.keterangan,
  });

  final IconData ikon;
  final String nama;
  final String keterangan;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Icon(ikon, size: 16, color: AppColors.primary),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            nama,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textStrong,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFFF0F6FF),
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: const Color(0xFFD3E4F7)),
          ),
          child: Text(
            keterangan,
            maxLines: 1,
            style: const TextStyle(
              color: AppColors.primary,
              fontSize: 9,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

/// Kartu ringkasan biaya: jenis, harga satuan, jumlah, dan total.
class _RingkasanBiaya extends StatelessWidget {
  const _RingkasanBiaya({
    required this.listrik,
    required this.nama,
    required this.harga,
    required this.jumlah,
    required this.total,
  });

  final bool listrik;
  final String nama;
  final int harga;
  final double jumlah;
  final int total;

  @override
  Widget build(BuildContext context) {
    final String satuanJumlah = listrik ? 'kWh' : 'liter';
    final String formattedJumlah = jumlah <= 0
        ? '- $satuanJumlah'
        : jumlah == jumlah.roundToDouble()
            ? '${jumlah.toInt()} $satuanJumlah'
            : '${jumlah.toString().replaceAll('.', ',')} $satuanJumlah';

    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF3FF),
        borderRadius: BorderRadius.circular(AppRadius.large),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                listrik ? Icons.bolt_rounded : Icons.local_gas_station_rounded,
                size: 15,
                color: AppColors.primary,
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                listrik
                    ? 'Ringkasan Biaya Daya Listrik'
                    : 'Ringkasan Biaya BBM',
                style: const TextStyle(
                  color: AppColors.primary,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          _BarisRingkasan(
            label: listrik ? 'Golongan Listrik' : 'Jenis BBM',
            nilai: nama,
          ),
          _BarisRingkasan(
            label: listrik ? 'Tarif per kWh' : 'Harga per liter',
            nilai: formatRupiahRp(harga),
          ),
          _BarisRingkasan(
            label: 'Jumlah pengajuan',
            nilai: formattedJumlah,
          ),
          const SizedBox(height: AppSpacing.sm),
          const Divider(height: 1, color: Color(0xFFD3E4F7)),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: <Widget>[
              const Expanded(
                child: Text(
                  'Total Estimasi Biaya',
                  style: TextStyle(
                    color: AppColors.textStrong,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                formatRupiahRp(total),
                style: const TextStyle(
                  color: AppColors.primary,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Satu baris label dan nilai di dalam ringkasan biaya.
class _BarisRingkasan extends StatelessWidget {
  const _BarisRingkasan({required this.label, required this.nilai});

  final String label;
  final String nilai;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 9),
            ),
          ),
          Text(
            nilai,
            style: const TextStyle(
              color: AppColors.textStrong,
              fontSize: 9.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Keterangan di bawah ringkasan biaya.
class _CatatanBiaya extends StatelessWidget {
  const _CatatanBiaya({required this.listrik});

  final bool listrik;

  @override
  Widget build(BuildContext context) {
    final String pesan = listrik
        ? 'Tarif listrik dapat berbeda sesuai kebijakan yang berlaku.'
        : 'Total biaya dihitung otomatis berdasarkan jenis BBM dan jumlah '
              'liter yang Anda ajukan.';

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF3FF),
        borderRadius: BorderRadius.circular(AppRadius.small),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Icon(
            Icons.info_outline_rounded,
            size: 14,
            color: AppColors.primary,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              pesan,
              style: const TextStyle(
                color: AppColors.primary,
                fontSize: 8.5,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Peringatan kalau master energi belum tersedia di server.
class _MasterKosong extends StatelessWidget {
  const _MasterKosong({required this.pesan});

  final String pesan;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4E5),
        borderRadius: BorderRadius.circular(AppRadius.medium),
        border: Border.all(color: const Color(0xFFFFD8A8)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Icon(
            Icons.warning_amber_rounded,
            size: 15,
            color: Color(0xFF8A5A00),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              pesan,
              style: const TextStyle(
                color: Color(0xFF8A5A00),
                fontSize: 8.5,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tombol pilihan jenis pengajuan.
class _PilihJenis extends StatelessWidget {
  const _PilihJenis({
    required this.label,
    required this.ikon,
    required this.aktif,
    required this.onTap,
  });

  final String label;
  final IconData ikon;
  final bool aktif;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.medium),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        decoration: BoxDecoration(
          color: aktif ? AppColors.primarySoft : Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.medium),
          border: Border.all(
            color: aktif ? AppColors.primary : AppColors.border,
            width: aktif ? 1.4 : 1,
          ),
        ),
        child: Column(
          children: <Widget>[
            Icon(
              ikon,
              size: 20,
              color: aktif ? AppColors.primary : AppColors.textMuted,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              label,
              style: TextStyle(
                color: aktif ? AppColors.primary : AppColors.textMuted,
                fontSize: 9,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
