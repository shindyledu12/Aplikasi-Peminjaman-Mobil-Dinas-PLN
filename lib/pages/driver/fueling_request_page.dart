import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../models/driver_task.dart';
import '../../models/fueling_request.dart';
import '../../models/vehicle.dart';
import '../../services/api_fueling_request_service.dart';
import '../../services/api_reference_service.dart';
import '../../state/auth_state.dart';
import '../../state/driver_task_state.dart';
import '../../utils/constants.dart';
import '../../utils/driver_identity.dart';
import '../../utils/format_rupiah.dart';
import '../../widgets/driver_ui.dart';
import '../../widgets/photo_picker_field.dart';
import '../../widgets/vehicle_photo.dart';
import 'driver_trip_page.dart';
import 'driver_waiting_page.dart';

/// Form pengajuan pengisian BBM atau daya oleh Driver.
///
/// Susunannya mengikuti desain Driver: informasi kendaraan, jenis pengajuan
/// (BBM atau Daya Listrik), pilihan jenis BBM beserta harga per liter,
/// jumlah liter, ringkasan biaya otomatis, foto indikator kendaraan, dan tombol kirim ke
/// Admin.
///
/// Harga dan tarif diambil dari master server (`dt_bbm` dan
/// `dt_tarif_listrik`), jadi tidak ada harga yang ditulis di dalam
/// aplikasi. Total biaya dihitung dari harga master itu dikalikan jumlah
/// yang diajukan.
class FuelingRequestPage extends StatefulWidget {
  const FuelingRequestPage({super.key, required this.task});

  final DriverTask task;

  @override
  State<FuelingRequestPage> createState() => _FuelingRequestPageState();
}

class _FuelingRequestPageState extends State<FuelingRequestPage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _jumlahController = TextEditingController();
  final TextEditingController _indikatorController = TextEditingController();

  /// Jenis energi yang dipilih Driver.
  ///
  /// Awalnya mengikuti kendaraan, tapi Driver boleh mengubahnya karena form
  /// menyediakan pilihan BBM dan Daya Listrik.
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

  /// Perkiraan jumlah pengisian dari jarak tempuh.
  ///
  /// Dipakai sebagai petunjuk, bukan nilai yang dipaksakan.
  int? get _suggestiJumlah {
    final double? jarak = widget.task.jarakKm;
    if (jarak == null || jarak <= 0) {
      return null;
    }
    if (_listrik) {
      // Untuk listrik, kWh mengikuti daya baterai dan jarak. Angka kasar
      // dipakai supaya Driver punya titik awal.
      return ((jarak / 20) * 6).ceil();
    }
    // Untuk bensin, sekitar 10 km per liter.
    return (jarak / 10).ceil();
  }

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

  /// Jumlah yang sedang diisi Driver.
  double get _jumlah {
    final String text = _jumlahController.text.trim().replaceAll(',', '.');
    return double.tryParse(text) ?? 0;
  }

  /// Total estimasi biaya dari harga master dikali jumlah pengajuan.
  int get _total => (_hargaSatuan * _jumlah).round();

  @override
  void initState() {
    super.initState();
    _energi = widget.task.energi ?? EnergyKind.bbm;
    _jumlahController.text = _suggestiJumlah?.toString() ?? '';
    _jumlahController.addListener(_hitungUlang);

    _muatReferensi();
  }

  @override
  void dispose() {
    _jumlahController
      ..removeListener(_hitungUlang)
      ..dispose();
    _indikatorController.dispose();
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

  /// Memilih jenis BBM yang paling cocok dengan kendaraan Driver.
  ///
  /// Nilai di kendaraan lebih pendek, misalnya "Pertal", sedangkan master
  /// memakai nama lengkap. Jadi pencocokan dilakukan pada awalan nama.
  int _cariBbmAwal(EnergyReference referensi) {
    if (referensi.bbm.isEmpty) {
      return -1;
    }

    final String jenisKendaraan = widget.task.jenisBbmKendaraan.trim();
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
          Text(
            _listrik ? 'Foto Indikator Baterai / Daya' : 'Foto Indikator BBM',
            style: const TextStyle(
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

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    if (_referensi == null) {
      setState(() => _error = 'Master energi belum termuat. Coba lagi.');
      return;
    }

    if (_foto == null) {
      setState(() => _error = 'Foto indikator kendaraan wajib diunggah');
      return;
    }

    setState(() => _mengirim = true);

    final DriverTaskState state = DriverTaskStateScope.of(context);
    final AuthState? auth = AuthStateScope.maybeOf(context);
    final ({String kdDriver, String kdUser, String nama, String noTelp}) identitas =
        driverIdentity(context);
    final String kdUserKirim = identitas.kdUser.isNotEmpty
        ? identitas.kdUser
        : (auth?.kdUser ?? widget.task.kdDriver);

    // Foto diunggah lebih dulu ke server, lalu nama berkasnya ikut dikirim
    // bersama pengajuan. Jadi fotonya benar-benar ada di server dan bisa
    // dilihat Admin dari perangkat lain.
    final String? namaFoto = await _unggahFoto(kdUserKirim);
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

    final FillingRequest request = FillingRequest(
      kdPengisian: '',
      kdPeminjaman: widget.task.kdPeminjaman,
      kdKendaraan: widget.task.vehicleCode,
      kdDriver: widget.task.kdDriver.isNotEmpty
          ? widget.task.kdDriver
          : identitas.kdDriver,
      energi: _energi,
      status: FillingRequestStatus.menunggu,
      kdBbm: _listrik ? '' : (_bbmTerpilih?.kode ?? ''),
      kdTarif: _listrik ? (_tarifTerpilih?.kode ?? '') : '',
      jenisBbm: _listrik ? '' : (_bbmTerpilih?.nama ?? ''),
      indikator: _listrik ? indikator : null,
      liter: _listrik ? null : jumlah,
      kwh: _listrik ? jumlah : null,
      catatan: widget.task.catatan ?? '',
      fotoIndikator: namaFoto,
    );

    final bool sukses = await state.kirimRequest(request);

    if (!mounted) {
      return;
    }

    if (!sukses) {
      setState(() {
        _mengirim = false;
        _error = state.error ?? 'Pengajuan gagal dikirim.';
      });
      return;
    }

    // Langsung ke layar "Menunggu Persetujuan Admin".
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => DriverWaitingPage(task: widget.task),
      ),
    );
  }

  void _langsungMulaiPerjalanan() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => DriverTripPage(task: widget.task),
      ),
    );
  }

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
            kdPeminjaman: widget.task.kdPeminjaman,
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: DriverAppBar(
        judul: _listrik
            ? 'Pengajuan Pengisian Daya Listrik'
            : 'Pengajuan Pengisian BBM',
        aksi: <Widget>[
          TextButton(
            onPressed: _langsungMulaiPerjalanan,
            child: const Text(
              'Lewati',
              style: TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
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
              _KartuKendaraan(task: widget.task),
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

                    // Untuk kendaraan listrik, persentase daya sebelum
                    // perjalanan disimpan di kolom `indikator` dan dipakai
                    // Admin saat menilai pengajuan.
                    if (_listrik) ...<Widget>[
                      TextFormField(
                        controller: _indikatorController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Persentase daya (%)',
                          hintText: 'mis. 60',
                          suffixText: '%',
                          prefixIcon: const Icon(
                            Icons.battery_charging_full_rounded,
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
                    ],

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
                        hintText: _listrik ? 'mis. 20' : 'mis. 10',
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

                    const SizedBox(height: AppSpacing.xl),
                    DriverCardTitle(
                      _listrik
                          ? 'Foto Indikator Baterai / Daya'
                          : 'Foto Indikator BBM',
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      _listrik
                          ? 'Foto indikator persentase daya baterai wajib diisi'
                          : 'Foto speedometer / indikator BBM wajib diisi',
                      style: const TextStyle(
                        color: AppColors.danger,
                        fontSize: 8.5,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    PhotoPickerField(
                      file: _foto,
                      placeholderIcon: Icons.photo_camera_outlined,
                      placeholderTitle: _listrik
                          ? 'Upload foto indikator daya'
                          : 'Upload foto indikator BBM',
                      placeholderSubtitle:
                          'Ambil foto speedometer/indikator atau pilih dari galeri',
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
                    const SizedBox(height: AppSpacing.md),
                    OutlinedButton.icon(
                      label: Text(
                        _listrik
                            ? 'Mulai Perjalanan Tanpa Pengisian Daya'
                            : 'Mulai Perjalanan Tanpa Pengisian BBM',
                      ),
                      icon: const Icon(Icons.play_arrow_rounded, size: 16),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        side: const BorderSide(
                          color: AppColors.primary,
                          width: 1.2,
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.medium),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onPressed: _langsungMulaiPerjalanan,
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
    if (_suggestiJumlah == null) {
      return _listrik
          ? 'Masukkan jumlah kWh yang di ajukan'
          : 'Masukkan jumlah liter yang di ajukan';
    }
    return 'Perkiraan dari jarak '
        '${widget.task.jarakKm!.toStringAsFixed(1)} km: '
        '$_suggestiJumlah ${_listrik ? 'kWh' : 'liter'}';
  }

  void _gantiEnergi(EnergyKind energi) {
    setState(() {
      _energi = energi;
      _jumlahController.text = _suggestiJumlah?.toString() ?? '';
      if (energi == EnergyKind.bbm) {
        _indikatorController.clear();
      }
    });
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
  const _KartuKendaraan({required this.task});

  final DriverTask task;

  @override
  Widget build(BuildContext context) {
    final String nama = task.namaKendaraan.isEmpty
        ? task.vehicleName
        : task.namaKendaraan;
    final String plat = task.plat.isEmpty ? task.plateNumber : task.plat;

    return DriverCard(
      anak: Row(
        children: <Widget>[
          SizedBox(
            width: 64,
            height: 46,
            child: VehiclePhoto(vehicle: task.vehicle),
          ),
          const SizedBox(width: AppSpacing.xl),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  plat,
                  style: const TextStyle(
                    color: AppColors.textStrong,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  nama,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 8.5,
                  ),
                ),
              ],
            ),
          ),
          Icon(
            task.vehicleType == VehicleType.motor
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
