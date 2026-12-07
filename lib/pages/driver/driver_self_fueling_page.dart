import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../models/fueling_request.dart';
import '../../models/vehicle.dart';
import '../../services/api_driver_service.dart';
import '../../services/api_fueling_request_service.dart';
import '../../services/api_reference_service.dart';
import '../../services/api_vehicle_service.dart';
import '../../state/auth_state.dart';
import '../../state/driver_task_state.dart';
import '../../utils/constants.dart';
import '../../utils/driver_identity.dart';
import '../../utils/format_rupiah.dart';
import '../../widgets/driver_ui.dart';
import '../../widgets/vehicle_photo.dart';

/// Form Pengisian Energi Mandiri untuk Driver (BBM & Listrik).
///
/// Fitur ini memungkinkan Driver melakukan pengisian BBM atau daya listrik
/// kendaraan dinas secara mandiri kapan saja tanpa harus menunggu penugasan
/// dari Admin.
///
/// - Kendaraan BBM: tersimpan ke `dt_transaksi_bbm`
/// - Kendaraan Listrik: tersimpan ke `dt_transaksi_charging`
/// Keduanya dengan status menunggu verifikasi Admin.
class DriverSelfFuelingPage extends StatefulWidget {
  const DriverSelfFuelingPage({super.key, this.initialVehicle});

  /// Kendaraan awal jika form dibuka langsung dari kartu kendaraan.
  final Vehicle? initialVehicle;

  @override
  State<DriverSelfFuelingPage> createState() => _DriverSelfFuelingPageState();
}

class _DriverSelfFuelingPageState extends State<DriverSelfFuelingPage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _jumlahController = TextEditingController();
  final TextEditingController _indikatorController = TextEditingController();
  final TextEditingController _catatanController = TextEditingController();

  Vehicle? _kendaraan;
  List<Vehicle> _daftarKendaraan = const <Vehicle>[];
  bool _memuatKendaraan = false;

  EnergyReference? _referensi;
  int _bbmIndex = -1;
  int _tarifIndex = -1;

  /// Jenis energi yang dipilih driver — bisa diubah manual via tab.
  EnergyKind _energiManual = EnergyKind.bbm;

  XFile? _foto;
  bool _mengirim = false;
  String? _error;

  BbmOption? get _bbmTerpilih {
    final List<BbmOption> daftar = _referensi?.bbm ?? const <BbmOption>[];
    if (_bbmIndex < 0 || _bbmIndex >= daftar.length) {
      return null;
    }
    return daftar[_bbmIndex];
  }

  bool get _isListrik => _energiManual == EnergyKind.listrik;

  TarifListrikOption? get _tarifTerpilih {
    final List<TarifListrikOption> daftar = _referensi?.tarif ?? const <TarifListrikOption>[];
    if (_tarifIndex < 0 || _tarifIndex >= daftar.length) return null;
    return daftar[_tarifIndex];
  }

  int get _hargaSatuan =>
      _isListrik ? (_tarifTerpilih?.tarifPerKwh ?? 0) : (_bbmTerpilih?.harga ?? 0);

  double get _jumlah {
    final String text = _jumlahController.text.trim().replaceAll(',', '.');
    return double.tryParse(text) ?? 0;
  }

  int get _total => (_hargaSatuan * _jumlah).round();

  @override
  void initState() {
    super.initState();
    _kendaraan = widget.initialVehicle;
    _jumlahController.addListener(_hitungUlang);
    _muatReferensiDanKendaraan();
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

  void _hitungUlang() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _muatReferensiDanKendaraan() async {
    setState(() => _memuatKendaraan = true);

    // 1. Muat master energi
    final DataResult<EnergyReference> hasilRef =
        await ApiReferenceService.create().load();

    if (mounted && hasilRef.isSuccess) {
      final EnergyReference referensi =
          hasilRef.data ?? EnergyReference.kosong;
      _referensi = referensi;
      if (_kendaraan?.isElectric ?? false) {
        _bbmIndex = -1;
        _tarifIndex = referensi.tarif.isNotEmpty ? 0 : -1;
        _energiManual = EnergyKind.listrik;
      } else {
        _bbmIndex = _cariBbmAwal(referensi, _kendaraan);
        _tarifIndex = -1;
        _energiManual = EnergyKind.bbm;
      }
    }

    // 2. Muat daftar kendaraan driver jika belum ada
    if (!mounted) {
      return;
    }

    final identity = driverIdentity(context);
    final String kdDriver = identity.kdDriver.isNotEmpty
        ? identity.kdDriver
        : (DriverTaskStateScope.maybeOf(context)?.kdDriver ?? '');

    final List<Vehicle> listKendaraan = <Vehicle>[];

    if (kdDriver.isNotEmpty) {
      final hasilDriver = await ApiDriverVehicleService.create()
          .loadMyVehicles(kdDriver: kdDriver);
      if (hasilDriver.isSuccess && (hasilDriver.data?.isNotEmpty ?? false)) {
        listKendaraan.addAll(hasilDriver.data ?? const <Vehicle>[]);
      }
    }

    // Selalu muat semua kendaraan agar motor dan kendaraan pool lainnya bisa dipilih
    final hasilSemua = await ApiVehicleService.create().loadVehicles();
    if (hasilSemua.isSuccess && (hasilSemua.data?.isNotEmpty ?? false)) {
      final semua = hasilSemua.data ?? const <Vehicle>[];
      final existingCodes = listKendaraan.map((v) => v.code).toSet();
      for (final v in semua) {
        if (!existingCodes.contains(v.code)) {
          listKendaraan.add(v);
        }
      }
    }

    if (!mounted) {
      return;
    }

    setState(() {
      _memuatKendaraan = false;
      _daftarKendaraan = listKendaraan;
      if (_kendaraan == null && listKendaraan.isNotEmpty) {
        _kendaraan = listKendaraan.first;
        if (_referensi != null) {
          if (_kendaraan!.isElectric) {
            _bbmIndex = -1;
            _tarifIndex = _referensi!.tarif.isNotEmpty ? 0 : -1;
            _energiManual = EnergyKind.listrik;
          } else {
            _bbmIndex = _cariBbmAwal(_referensi!, _kendaraan);
            _tarifIndex = -1;
            _energiManual = EnergyKind.bbm;
          }
        }
      }
    });
  }

  int _cariBbmAwal(EnergyReference referensi, Vehicle? vehicle) {
    if (referensi.bbm.isEmpty) {
      return -1;
    }
    if (vehicle == null) {
      return 0;
    }

    final String namaBbm = vehicle.fuelType.label;
    if (namaBbm.isEmpty) {
      return 0;
    }

    final String kunci = namaBbm.toLowerCase();
    for (int i = 0; i < referensi.bbm.length; i++) {
      final String nama = referensi.bbm[i].nama.toLowerCase();
      if (nama.contains(kunci) || kunci.contains(nama)) {
        return i;
      }
    }
    return 0;
  }

  void _pilihKendaraan(Vehicle v) {
    setState(() {
      _kendaraan = v;
      if (v.isElectric) {
        _bbmIndex = -1;
        _tarifIndex = (_referensi?.tarif.isNotEmpty ?? false) ? 0 : -1;
        _energiManual = EnergyKind.listrik;
      } else {
        _tarifIndex = -1;
        if (_referensi != null) _bbmIndex = _cariBbmAwal(_referensi!, v);
        _energiManual = EnergyKind.bbm;
      }
      _jumlahController.clear();
    });
  }

  void _gantiEnergi(EnergyKind energi) {
    if (_energiManual == energi) return;
    setState(() {
      _energiManual = energi;
      _jumlahController.clear();
      if (energi == EnergyKind.listrik) {
        _bbmIndex = -1;
        if (_referensi != null && _referensi!.tarif.isNotEmpty) {
          _tarifIndex = 0;
        }
      } else {
        _tarifIndex = -1;
        if (_referensi != null && _kendaraan != null) {
          _bbmIndex = _cariBbmAwal(_referensi!, _kendaraan);
        } else if (_referensi != null && _referensi!.bbm.isNotEmpty) {
          _bbmIndex = 0;
        }
      }
    });
  }

  void _tambahLiter(double jumlah) {
    final double sekarang = _jumlah;
    final double baru = sekarang + jumlah;
    _jumlahController.text =
        baru == baru.roundToDouble() ? '${baru.toInt()}' : baru.toStringAsFixed(1);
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
            'Unggah Foto Indikator',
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
              size: 20,
              color: AppColors.primary,
            ),
            title: const Text(
              'Ambil Foto (Kamera)',
              style: TextStyle(
                color: AppColors.textStrong,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ListTile(
            onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
            leading: const Icon(
              Icons.photo_library_outlined,
              size: 20,
              color: AppColors.primary,
            ),
            title: const Text(
              'Pilih dari Galeri',
              style: TextStyle(
                color: AppColors.textStrong,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
        ],
      ),
    ),
  );

  Future<String?> _unggahFoto(String kdUser) async {
    final XFile? file = _foto;
    if (file == null) {
      return null;
    }

    try {
      final List<int> bytes = await file.readAsBytes();
      final String nama =
          'foto_indikator_${DateTime.now().millisecondsSinceEpoch}.jpg';

      final DataResult<String> hasil = await ApiFuelingRequestService.create()
          .unggahFoto(
            bytes: bytes,
            filename: nama,
            kdUser: kdUser,
            kdPeminjaman: '',
            jenis: 'foto_indikator',
          );

      if (hasil.isError) {
        return null;
      }
      return hasil.data;
    } catch (_) {
      return null;
    }
  }

  Future<void> _kirim() async {
    setState(() => _error = null);

    if (_kendaraan == null) {
      setState(() => _error = 'Pilih kendaraan dinas terlebih dahulu.');
      return;
    }

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    if (_isListrik) {
      if (_tarifTerpilih == null) {
        setState(() => _error = 'Pilih tarif listrik terlebih dahulu.');
        return;
      }
    } else {
      if (_bbmTerpilih == null) {
        setState(() => _error = 'Pilih jenis BBM terlebih dahulu.');
        return;
      }
    }

    if (_jumlah <= 0) {
      setState(() => _error = _isListrik
          ? 'Jumlah daya listrik (kWh) harus lebih dari 0.'
          : 'Jumlah liter harus lebih dari 0.');
      return;
    }

    if (_foto == null) {
      setState(() => _error = 'Foto indikator kendaraan wajib diunggah.');
      return;
    }

    setState(() => _mengirim = true);

    final DriverTaskState state = DriverTaskStateScope.of(context);
    final AuthState? auth = AuthStateScope.maybeOf(context);
    final ({String kdDriver, String kdUser, String nama, String noTelp}) identitas =
        driverIdentity(context);

    final String kdDriverKirim = identitas.kdDriver.isNotEmpty
        ? identitas.kdDriver
        : (state.kdDriver ?? '');
    final String kdUserKirim = identitas.kdUser.isNotEmpty
        ? identitas.kdUser
        : (auth?.kdUser ?? kdDriverKirim);

    // Unggah foto terlebih dahulu
    final String? namaFoto = await _unggahFoto(kdUserKirim);
    if (namaFoto == null) {
      if (!mounted) {
        return;
      }
      setState(() {
        _mengirim = false;
        _error = 'Foto indikator gagal diunggah ke server. Coba lagi.';
      });
      return;
    }

    final double? indikator = double.tryParse(_indikatorController.text.trim());
    final String catatan = _catatanController.text.trim();

    final DataResult<FillingRequest> hasil =
        await state.submitSelfServiceFueling(
          kdKendaraan: _kendaraan!.code,
          kdBbm: _isListrik ? '' : _bbmTerpilih!.kode,
          liter: _isListrik ? 0 : _jumlah,
          energi: _isListrik ? EnergyKind.listrik : EnergyKind.bbm,
          kdTarif: _isListrik ? _tarifTerpilih!.kode : null,
          kwh: _isListrik ? _jumlah : null,
          km: null,
          indikator: indikator,
          catatan: catatan.isNotEmpty
              ? catatan
              : (_isListrik
                  ? 'Pengisian Listrik Mandiri Driver'
                  : 'Pengisian BBM Mandiri Driver'),
          foto: namaFoto,
          hargaPerLiter: _hargaSatuan,
        );

    if (!mounted) {
      return;
    }

    setState(() => _mengirim = false);

    if (hasil.isError) {
      setState(() {
        _error = hasil.errorMessage ?? 'Gagal menyimpan pengisian energi mandiri.';
      });
      return;
    }

    // Tampilkan dialog berhasil
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: <Widget>[
            Icon(Icons.check_circle_rounded, color: Color(0xFF14803C), size: 24),
            SizedBox(width: 8),
            Text(
              'Pengisian Disimpan',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              _isListrik
                  ? 'Pengisian listrik mandiri berhasil diajukan untuk verifikasi Admin. Setelah disetujui, silakan unggah bukti struk pembelian di menu Beranda.'
                  : 'Pengisian BBM mandiri berhasil diajukan untuk verifikasi Admin. Setelah disetujui, silakan unggah bukti struk pembelian di menu Beranda.',
              style: const TextStyle(fontSize: 11, height: 1.4),
            ),
            const SizedBox(height: AppSpacing.md),
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                children: <Widget>[
                  _RingkasanItem(
                    label: 'Kendaraan',
                    nilai: '${_kendaraan!.name} (${_kendaraan!.plateNumber})',
                  ),
                  if (_isListrik)
                    _RingkasanItem(
                      label: 'Tarif',
                      nilai:
                          '${_tarifTerpilih?.golongan ?? '-'} (${_jumlah.toStringAsFixed(1)} kWh)',
                    )
                  else
                    _RingkasanItem(
                      label: 'BBM',
                      nilai: '${_bbmTerpilih?.nama ?? '-'} (${_jumlah.toStringAsFixed(1)} L)',
                    ),
                  _RingkasanItem(
                    label: 'Total Biaya',
                    nilai: formatRupiahRp(_total),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: <Widget>[
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () {
              Navigator.of(ctx).pop();
              Navigator.of(context).pop(true);
            },
            child: const Text('OK', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  void _bukaPilihKendaraan() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (BuildContext ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: AppSpacing.xl),
                child: Text(
                  'Pilih Kendaraan Dinas',
                  style: TextStyle(
                    color: AppColors.textStrong,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              const Divider(height: 1),
              Expanded(
                child: ListView.separated(
                  itemCount: _daftarKendaraan.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (BuildContext _, int index) {
                    final Vehicle v = _daftarKendaraan[index];
                    final bool dipilih = _kendaraan?.code == v.code;
                    return ListTile(
                      onTap: () {
                        _pilihKendaraan(v);
                        Navigator.of(ctx).pop();
                      },
                      leading: SizedBox(
                        width: 48,
                        height: 36,
                        child: VehiclePhoto(
                          vehicle: v,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      title: Text(
                        v.name,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight:
                              dipilih ? FontWeight.w700 : FontWeight.w600,
                          color: dipilih
                              ? AppColors.primary
                              : AppColors.textStrong,
                        ),
                      ),
                      subtitle: Text(
                        '${v.plateNumber} • ${v.type.label} • ${v.isElectric ? 'Listrik' : v.fuelType.label}',
                        style: const TextStyle(fontSize: 9.5),
                      ),
                      trailing: dipilih
                          ? const Icon(
                              Icons.check_circle_rounded,
                              color: AppColors.primary,
                              size: 18,
                            )
                          : null,
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const DriverAppBar(judul: 'Pengisian Energi Mandiri'),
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
              // Informasi Mandiri
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(AppRadius.medium),
                  border: Border.all(color: const Color(0xFFBFDBFE)),
                ),
                child: const Row(
                  children: <Widget>[
                    Icon(
                      Icons.info_outline_rounded,
                      size: 16,
                      color: Color(0xFF1D4ED8),
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Pengisian energi ini dilakukan secara mandiri oleh Driver tanpa harus menunggu penugasan dari Admin.',
                        style: TextStyle(
                          color: Color(0xFF1D4ED8),
                          fontSize: 9.5,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),

              // Bagian 1: Pilih Kendaraan
              const DriverCardTitle('Kendaraan Dinas'),
              const SizedBox(height: AppSpacing.md),
              _buildKartuKendaraan(),
              const SizedBox(height: AppSpacing.xl),

              // Bagian 2: Pilihan Energi & Jumlah
              DriverCard(
                anak: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const DriverCardTitle('Jenis Energi'),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: _PilihJenis(
                            label: 'BBM',
                            ikon: Icons.local_gas_station_rounded,
                            aktif: !_isListrik,
                            onTap: () => _gantiEnergi(EnergyKind.bbm),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: _PilihJenis(
                            label: 'Daya Listrik',
                            ikon: Icons.bolt_rounded,
                            aktif: _isListrik,
                            onTap: () => _gantiEnergi(EnergyKind.listrik),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xl),

                    DriverCardTitle(_isListrik
                        ? 'Detail Pengisian Listrik'
                        : 'Detail Pengisian BBM'),
                    const SizedBox(height: AppSpacing.lg),

                    if (_isListrik)
                      _PilihTarifDropdown(
                        referensi: _referensi,
                        index: _tarifIndex,
                        onUbah: (int idx) => setState(() => _tarifIndex = idx),
                      )
                    else
                      _PilihBbmDropdown(
                        referensi: _referensi,
                        index: _bbmIndex,
                        onUbah: (int idx) => setState(() => _bbmIndex = idx),
                      ),
                    const SizedBox(height: AppSpacing.xl),

                    // Input Jumlah
                    TextFormField(
                      controller: _jumlahController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: _isListrik ? 'Jumlah Daya (kWh)' : 'Jumlah Liter (L)',
                        hintText: _isListrik ? 'mis. 10' : 'mis. 25',
                        suffixText: _isListrik ? 'kWh' : 'L',
                        prefixIcon: Icon(
                          _isListrik
                              ? Icons.bolt_rounded
                              : Icons.local_gas_station_rounded,
                          size: 16,
                          color: AppColors.primary,
                        ),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: AppSpacing.md,
                        ),
                        border: _inputBorder(),
                        enabledBorder: _inputBorder(),
                        focusedBorder: _inputBorder(fokus: true),
                        labelStyle: const TextStyle(fontSize: 10),
                        hintStyle: const TextStyle(fontSize: 10),
                      ),
                      validator: (String? val) {
                        final String teks = (val ?? '').trim();
                        if (teks.isEmpty) {
                          return _isListrik
                              ? 'Jumlah kWh wajib diisi'
                              : 'Jumlah liter wajib diisi';
                        }
                        final double? angka =
                            double.tryParse(teks.replaceAll(',', '.'));
                        if (angka == null || angka <= 0) {
                          return _isListrik
                              ? 'Masukkan angka kWh yang valid (> 0)'
                              : 'Masukkan angka liter yang valid (> 0)';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),

                    // Preset chips
                    Wrap(
                      spacing: 8,
                      children: _isListrik
                          ? <Widget>[
                              _PresetChip(
                                  label: '+5 kWh',
                                  onTap: () => _tambahLiter(5)),
                              _PresetChip(
                                  label: '+10 kWh',
                                  onTap: () => _tambahLiter(10)),
                              _PresetChip(
                                  label: '+20 kWh',
                                  onTap: () => _tambahLiter(20)),
                              _PresetChip(
                                  label: '+50 kWh',
                                  onTap: () => _tambahLiter(50)),
                            ]
                          : <Widget>[
                              _PresetChip(
                                  label: '+10 L',
                                  onTap: () => _tambahLiter(10)),
                              _PresetChip(
                                  label: '+20 L',
                                  onTap: () => _tambahLiter(20)),
                              _PresetChip(
                                  label: '+30 L',
                                  onTap: () => _tambahLiter(30)),
                              _PresetChip(
                                  label: '+50 L',
                                  onTap: () => _tambahLiter(50)),
                            ],
                    ),
                    const SizedBox(height: AppSpacing.xl),

                    // Ringkasan Biaya Otomatis
                    _RingkasanBiayaMandiri(
                      jenisEnergi: _isListrik
                          ? (_tarifTerpilih?.golongan ?? '-')
                          : (_bbmTerpilih?.nama ?? '-'),
                      hargaSatuan: _hargaSatuan,
                      jumlah: _jumlah,
                      total: _total,
                      isListrik: _isListrik,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),

              // Bagian 3: Catatan
              DriverCard(
                anak: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const DriverCardTitle('Catatan (Opsional)'),
                    const SizedBox(height: AppSpacing.lg),

                    TextFormField(
                      controller: _catatanController,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: 'Catatan / Keperluan',
                        hintText: 'mis. Pengisian rutin operasional dinas',
                        prefixIcon: const Icon(
                          Icons.notes_rounded,
                          size: 16,
                        ),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: AppSpacing.md,
                        ),
                        border: _inputBorder(),
                        enabledBorder: _inputBorder(),
                        focusedBorder: _inputBorder(fokus: true),
                        labelStyle: const TextStyle(fontSize: 10),
                        hintStyle: const TextStyle(fontSize: 10),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),

              // Bagian 4: Foto Indikator
              DriverCard(
                anak: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const DriverCardTitle('Foto Indikator'),
                    const SizedBox(height: AppSpacing.sm),
                    const Text(
                      'Unggah foto indikator kendaraan sebelum pengisian untuk dikirim ke Admin.',
                      style: TextStyle(
                        color: AppColors.textSubtle,
                        fontSize: 9,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    _buildFotoPicker(),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xxl),

              if (_error != null) ...<Widget>[
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFDE8E8),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFF87171)),
                  ),
                  child: Row(
                    children: <Widget>[
                      const Icon(
                        Icons.error_outline,
                        color: Color(0xFFDC2626),
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _error!,
                          style: const TextStyle(
                            color: Color(0xFFDC2626),
                            fontSize: 9.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
              ],

              // Tombol Kirim
              DriverPrimaryButton(
                label: _isListrik ? 'Kirim Pengisian Listrik' : 'Kirim Pengisian BBM',
                ikon: _isListrik
                    ? Icons.bolt_rounded
                    : Icons.local_gas_station_rounded,
                busy: _mengirim,
                onPressed: _kirim,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildKartuKendaraan() {
    if (_memuatKendaraan) {
      return const DriverCard(
        anak: Padding(
          padding: EdgeInsets.all(AppSpacing.lg),
          child: Center(
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        ),
      );
    }

    if (_kendaraan == null) {
      return DriverCard(
        anak: Row(
          children: <Widget>[
            const Icon(
              Icons.directions_car_outlined,
              size: 24,
              color: AppColors.textSubtle,
            ),
            const SizedBox(width: AppSpacing.md),
            const Expanded(
              child: Text(
                'Belum ada kendaraan dipilih',
                style: TextStyle(color: AppColors.textSubtle, fontSize: 10.5),
              ),
            ),
            if (_daftarKendaraan.isNotEmpty)
              TextButton(
                onPressed: _bukaPilihKendaraan,
                child: const Text('Pilih Kendaraan'),
              ),
          ],
        ),
      );
    }

    final Vehicle v = _kendaraan!;
    return DriverCard(
      anak: Row(
        children: <Widget>[
          SizedBox(
            width: 60,
            height: 46,
            child: VehiclePhoto(
              vehicle: v,
              borderRadius: BorderRadius.circular(AppRadius.medium),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  v.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textStrong,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  v.plateNumber,
                  style: const TextStyle(
                    color: AppColors.textSubtle,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  v.isElectric
                      ? 'Energi: Listrik'
                      : 'Tipe BBM: ${v.fuelType.label}',
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontSize: 8.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          if (_daftarKendaraan.length > 1)
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 28),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                side: const BorderSide(color: AppColors.primary),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              onPressed: _bukaPilihKendaraan,
              child: const Text(
                'Ganti',
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFotoPicker() {
    if (_foto == null) {
      return InkWell(
        onTap: _pilihFoto,
        borderRadius: BorderRadius.circular(AppRadius.medium),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(AppRadius.medium),
            border: Border.all(
              color: AppColors.border,
              style: BorderStyle.solid,
            ),
          ),
          child: const Column(
            children: <Widget>[
              Icon(
                Icons.add_a_photo_outlined,
                size: 28,
                color: AppColors.primary,
              ),
              SizedBox(height: AppSpacing.sm),
              Text(
                'Ambil / Pilih Foto Indikator',
                style: TextStyle(
                  color: AppColors.primary,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
              SizedBox(height: 2),
              Text(
                'Format JPG, PNG (maks. 5MB)',
                style: TextStyle(
                  color: AppColors.textSubtle,
                  fontSize: 8,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(AppRadius.medium),
        border: Border.all(color: const Color(0xFFBFDBFE)),
      ),
      child: Row(
        children: <Widget>[
          const Icon(
            Icons.receipt_long_rounded,
            color: AppColors.primary,
            size: 20,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  _foto!.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textStrong,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Text(
                  'Foto siap dikirim',
                  style: TextStyle(
                    color: Color(0xFF14803C),
                    fontSize: 8.5,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => setState(() => _foto = null),
            icon: const Icon(
              Icons.close_rounded,
              size: 18,
              color: Color(0xFFDC2626),
            ),
            tooltip: 'Hapus foto',
          ),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 26),
              padding: const EdgeInsets.symmetric(horizontal: 6),
            ),
            onPressed: _pilihFoto,
            child: const Text('Ganti', style: TextStyle(fontSize: 9)),
          ),
        ],
      ),
    );
  }

  OutlineInputBorder _inputBorder({bool fokus = false}) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.medium),
      borderSide: BorderSide(
        color: fokus ? AppColors.primary : AppColors.border,
        width: fokus ? 1.5 : 1,
      ),
    );
  }
}

class _PresetChip extends StatelessWidget {
  const _PresetChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFFEFF6FF),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: const Color(0xFFBFDBFE)),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: AppColors.primary,
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _RingkasanBiayaMandiri extends StatelessWidget {
  const _RingkasanBiayaMandiri({
    required this.jenisEnergi,
    required this.hargaSatuan,
    required this.jumlah,
    required this.total,
    required this.isListrik,
  });

  final String jenisEnergi;
  final int hargaSatuan;
  final double jumlah;
  final int total;
  final bool isListrik;

  @override
  Widget build(BuildContext context) {
    final String satuan = isListrik ? 'kWh' : 'L';
    final String satuanLabel = isListrik ? 'per kWh' : 'per liter';
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(AppRadius.medium),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              const Text(
                'Estimasi Biaya:',
                style: TextStyle(
                  color: AppColors.textStrong,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                formatRupiahRp(total),
                style: const TextStyle(
                  color: AppColors.primary,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '$jenisEnergi • ${formatRupiahRp(hargaSatuan)} $satuanLabel × ${jumlah.toStringAsFixed(1)} $satuan',
            style: const TextStyle(color: AppColors.textSubtle, fontSize: 8.5),
          ),
        ],
      ),
    );
  }
}

class _PilihBbmDropdown extends StatelessWidget {
  const _PilihBbmDropdown({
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
      return Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(AppRadius.medium),
        ),
        child: const Text(
          'Memuat daftar BBM...',
          style: TextStyle(color: AppColors.textSubtle, fontSize: 10),
        ),
      );
    }

    final int terpilih = index >= 0 && index < daftar.length ? index : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const Text(
          'Jenis BBM',
          style: TextStyle(
            color: AppColors.textStrong,
            fontSize: 10,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        DropdownButtonFormField<int>(
          key: ValueKey<int>(terpilih),
          initialValue: terpilih,
          isExpanded: true,
          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
          items: <DropdownMenuItem<int>>[
            for (int i = 0; i < daftar.length; i++)
              DropdownMenuItem<int>(
                value: i,
                child: Row(
                  children: <Widget>[
                    const Icon(
                      Icons.local_gas_station_rounded,
                      size: 16,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        daftar[i].nama,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textStrong,
                        ),
                      ),
                    ),
                    Text(
                      '${formatRupiahRp(daftar[i].harga)} / L',
                      style: const TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
          ],
          onChanged: (int? nilai) {
            if (nilai != null) {
              onUbah(nilai);
            }
          },
          decoration: InputDecoration(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.medium),
              borderSide: const BorderSide(color: AppColors.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.medium),
              borderSide: const BorderSide(color: AppColors.border),
            ),
          ),
        ),
      ],
    );
  }
}

class _PilihTarifDropdown extends StatelessWidget {
  const _PilihTarifDropdown({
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
      return Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(AppRadius.medium),
        ),
        child: const Text(
          'Memuat daftar tarif listrik...',
          style: TextStyle(color: AppColors.textSubtle, fontSize: 10),
        ),
      );
    }

    final int terpilih = index >= 0 && index < daftar.length ? index : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const Text(
          'Golongan Tarif Listrik',
          style: TextStyle(
            color: AppColors.textStrong,
            fontSize: 10,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        DropdownButtonFormField<int>(
          key: ValueKey<int>(terpilih),
          initialValue: terpilih,
          isExpanded: true,
          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
          items: <DropdownMenuItem<int>>[
            for (int i = 0; i < daftar.length; i++)
              DropdownMenuItem<int>(
                value: i,
                child: Row(
                  children: <Widget>[
                    const Icon(
                      Icons.bolt_rounded,
                      size: 16,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        daftar[i].golongan,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textStrong,
                        ),
                      ),
                    ),
                    Text(
                      '${formatRupiahRp(daftar[i].tarifPerKwh)} / kWh',
                      style: const TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
          ],
          onChanged: (int? nilai) {
            if (nilai != null) {
              onUbah(nilai);
            }
          },
          decoration: InputDecoration(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.medium),
              borderSide: const BorderSide(color: AppColors.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.medium),
              borderSide: const BorderSide(color: AppColors.border),
            ),
          ),
        ),
      ],
    );
  }
}

class _RingkasanItem extends StatelessWidget {
  const _RingkasanItem({required this.label, required this.nilai});

  final String label;
  final String nilai;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 80,
            child: Text(
              label,
              style: const TextStyle(color: AppColors.textSubtle, fontSize: 9.5),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              nilai,
              style: const TextStyle(
                color: AppColors.textStrong,
                fontSize: 9.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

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
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        decoration: BoxDecoration(
          color: aktif ? AppColors.primarySoft : Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.medium),
          border: Border.all(
            color: aktif ? AppColors.primary : AppColors.border,
            width: aktif ? 1.5 : 1,
          ),
        ),
        child: Column(
          children: <Widget>[
            Icon(
              ikon,
              size: 20,
              color: aktif ? AppColors.primary : AppColors.textMuted,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                color: aktif ? AppColors.primary : AppColors.textMuted,
                fontSize: 10,
                fontWeight: aktif ? FontWeight.w700 : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
