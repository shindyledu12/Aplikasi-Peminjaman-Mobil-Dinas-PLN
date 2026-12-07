import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/titik_lokasi.dart';
import '../models/vehicle.dart';
import '../services/api_vehicle_service.dart';
import '../services/location_geocoder.dart';
import '../services/map_launcher.dart';
import '../services/api_fueling_request_service.dart';
import '../state/auth_state.dart';
import '../state/loan_state.dart';
import '../utils/alamat_clipboard.dart';
import '../utils/jarak.dart';
import '../widgets/jarak_info.dart';
import '../services/peta_tautan.dart';
import '../widgets/map_picker.dart';
import '../widgets/vehicle_photo.dart';
import 'queue_page.dart';

class LoanApplicationPage extends StatefulWidget {
  const LoanApplicationPage({super.key, this.vehicle});

  final Vehicle? vehicle;

  @override
  State<LoanApplicationPage> createState() => _LoanApplicationPageState();
}

class _LoanApplicationPageState extends State<LoanApplicationPage> {
  static const Color _primaryBlue = Color(0xFF0B75D1);

  final _formKey = GlobalKey<FormState>();
  final _passengerController = TextEditingController(text: '4');
  final _purposeController = TextEditingController(
    text: 'Kegiatan monitoring lapangan',
  );

  VehicleType? _selectedType;
  Vehicle? _selectedVehicle;

  /// Tanggal hari ini dipakai sebagai tanggal pinjam/kembali bawaan,
  /// supaya formulir tidak pernah default ke tanggal yang sudah lewat.
  static final DateTime _hariIni = DateTime.now();

  String _borrowDate = _formatDate(_hariIni);
  String _borrowTime = '09.00';
  String _returnDate = _formatDate(_hariIni);
  String _returnTime = '15.00';

  /// Nilai asli tanggal/waktu dari picker, dipakai untuk dikirim ke server
  /// dalam format `YYYY-MM-DD` dan `HH:MM:SS`.
  DateTime _borrowDateValue = _hariIni;
  DateTime _returnDateValue = _hariIni;
  TimeOfDay _borrowTimeValue = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay _returnTimeValue = const TimeOfDay(hour: 15, minute: 0);

  /// Lokasi jemput dan tujuan masih kosong; keduanya diisi lewat pemilih
  /// lokasi yang bisa langsung membuka aplikasi peta.
  String _pickupLocation = '';
  String _destination = '';

  /// Titik peta yang dipilih untuk tiap lokasi, disimpan terpisah dari
  /// alamatnya: alamatnya berupa nama tempat tidak membawa koordinat,
  /// jadi tanpa penyimpanan ini titik yang sudah tepat hilang begitu
  /// sheet ditutup dan dibuka lagi.
  TitikLokasi? _pickupTitik;
  TitikLokasi? _destinationTitik;

  /// Daftar kendaraan dari database (`kendaraan.php`), bukan data dummy.
  Future<DataResult<List<Vehicle>>>? _vehiclesFuture;

  String? _errorMessage;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _vehiclesFuture = ApiVehicleService.create().loadVehicles();
  }

  /// Mengambil ulang daftar kendaraan dari database.
  void _reloadVehicles() {
    setState(() {
      _vehiclesFuture = ApiVehicleService.create().loadVehicles();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) {
      return;
    }

    if (widget.vehicle != null) {
      _selectedType = widget.vehicle!.type;
      _selectedVehicle = widget.vehicle;
    } else {
      _selectedType = VehicleType.mobil;
    }
    _initialized = true;
  }

  @override
  void dispose() {
    _passengerController.dispose();
    _purposeController.dispose();
    super.dispose();
  }

  void _selectType(VehicleType type) {
    setState(() {
      _selectedType = type;
      if (_selectedVehicle?.type != type) {
        _selectedVehicle = null;
        LoanStateScope.of(context).clearSelectedVehicle();
      }
    });
  }

  void _selectVehicle(Vehicle? vehicle) {
    if (vehicle == null) {
      return;
    }
    setState(() {
      _selectedVehicle = vehicle;
      _errorMessage = null;
    });
    LoanStateScope.of(context).selectVehicle(vehicle);
  }

  Future<void> _pickDate({required bool borrow}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: borrow ? _borrowDateValue : _returnDateValue,
      // Peminjaman tidak boleh memakai tanggal yang sudah lewat.
      firstDate: _hariIni,
      lastDate: DateTime(_hariIni.year + 4),
    );
    if (picked == null) {
      return;
    }
    setState(() {
      if (borrow) {
        _borrowDate = _formatDate(picked);
        _borrowDateValue = picked;
      } else {
        _returnDate = _formatDate(picked);
        _returnDateValue = picked;
      }
    });
  }

  Future<void> _pickTime({required bool borrow}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: borrow ? _borrowTimeValue : _returnTimeValue,
    );
    if (picked == null) {
      return;
    }
    final value =
        '${picked.hour.toString().padLeft(2, '0')}.${picked.minute.toString().padLeft(2, '0')}';
    setState(() {
      if (borrow) {
        _borrowTime = value;
        _borrowTimeValue = picked;
      } else {
        _returnTime = value;
        _returnTimeValue = picked;
      }
    });
  }

  /// Jam rencana dalam format "HH:MM".
  ///
  /// Dikirim ke backend supaya Driver melihat jadwal lengkap di form
  /// penugasannya, bukan hanya tanggalnya.
  static String _formatJam(TimeOfDay waktu) =>
      '${waktu.hour.toString().padLeft(2, '0')}:'
      '${waktu.minute.toString().padLeft(2, '0')}';

  static String _formatDate(DateTime date) {
    const months = [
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
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  /// Membuka pemilih lokasi untuk isian Lokasi Jemput ([jemput] = `true`)
  /// atau Tujuan.
  ///
  /// Di dalamnya ada kolom alamat serta tombol yang langsung membuka
  /// aplikasi peta untuk mencari tempatnya.
  Future<void> _openLocationPicker({required bool jemput}) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
      ),
      builder: (_) => _LocationPickerSheet(
        title: jemput ? 'Lokasi Jemput' : 'Tujuan',
        hint: jemput
            ? 'Cari alamat atau nama tempat penjemputan'
            : 'Cari alamat atau nama tempat tujuan',
        initialValue: jemput ? _pickupLocation : _destination,
        titikAwal: jemput ? _pickupTitik : _destinationTitik,
        onSave: (value) {
          setState(() {
            if (jemput) {
              _pickupLocation = value;
            } else {
              _destination = value;
            }
            _errorMessage = null;
          });
        },
        onSaveTitik: (titik) {
          setState(() {
            if (jemput) {
              _pickupTitik = titik;
            } else {
              _destinationTitik = titik;
            }
          });
        },
      ),
    );
  }

  /// Perkiraan jarak tempuh dari titik jemput ke tujuan.
  ///
  /// Null kalau salah satu titiknya belum dipilih.
  double? get _jarakTerhitung => Jarak.antara(_pickupTitik, _destinationTitik);

  Future<void> _submit() async {
    setState(() {
      _errorMessage = null;
    });

    if (_selectedVehicle == null) {
      setState(() {
        _errorMessage = 'Pilih kendaraan terlebih dahulu';
      });
      return;
    }

    // Tujuan dipakai sebagai kolom `tujuan` di database, jadi wajib ada.
    if (_destination.trim().isEmpty) {
      setState(() {
        _errorMessage = 'Isi tujuan perjalanan terlebih dahulu.';
      });
      return;
    }

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    FocusManager.instance.primaryFocus?.unfocus();

    // Pengajuan dikirim ke backend; kredensial user diambil dari session
    // supaya `dt_peminjaman.kd_user` terisi otomatis.
    final error = await LoanStateScope.of(context).submit(
      vehicle: _selectedVehicle!,
      borrowDate: _borrowDate,
      borrowTime: _borrowTime,
      returnDate: _returnDate,
      returnTime: _returnTime,
      destination: _destination,
      passengerCount: _passengerController.text,
      purpose: _purposeController.text,
      borrowDateValue: _borrowDateValue,
      returnDateValue: _returnDateValue,
      borrowTimeValue: _borrowTimeValue,
      returnTimeValue: _returnTimeValue,
      kdUser: AuthStateScope.maybeOf(context)?.kdUser ?? '',
    );

    if (!mounted) {
      return;
    }

    if (error != null) {
      setState(() {
        _errorMessage = error;
      });
      return;
    }

    // Pengajuan yang baru dibuat langsung dibawa ke Antrean Saya lewat
    // nomornya, supaya halaman itu menampilkan pengajuan ini saja dengan
    // status "Menunggu persetujuan" — bukan peminjaman lain yang kebetulan
    // sedang aktif. Statusnya tetap `menunggu` di database sampai Admin
    // menyetujuinya; aplikasi tidak pernah mengubahnya menjadi disetujui
    // atau perjalanan aktif hanya karena pengajuan berhasil dikirim.
    final LoanState loanState = LoanStateScope.of(context);
    final String nomor = loanState.submittedNumber?.trim() ?? '';
    final bool adaNomor = nomor.isNotEmpty && nomor != '-';

    // Data keberangkatan disimpan di backend supaya Driver bisa melihatnya
    // saat mengisi pengajuan pengisian: perkiraan jarak tempuh dan jam
    // rencana mulai serta selesai. Kegagalan menyimpan tidak membatalkan
    // pengajuan peminjaman yang sudah berhasil.
    final double? jarak = _jarakTerhitung;
    if (adaNomor && jarak != null) {
      await ApiFuelingRequestService.create().simpanKeberangkatan(
        kdPeminjaman: nomor,
        jarakKm: jarak,
        jamMulai: _formatJam(_borrowTimeValue),
        jamSelesai: _formatJam(_returnTimeValue),
        // Titik peta yang dipilih User di form, supaya halaman pelacakan
        // (User & Driver) punya rute jalan dan posisi kendaraan. Tanpa
        // pilihan peta, ketiganya dikirim kosong dan peta tidak tampil.
        lokasiJemput: _pickupLocation,
        jemput: _pickupTitik,
        tujuanTitik: _destinationTitik,
      );
    }

    if (!mounted) {
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => QueuePage(kdPeminjaman: adaNomor ? nomor : null),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    LoanStateScope.of(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.white,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: true,
          leading: IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back, size: 20),
            tooltip: 'Kembali',
          ),
          title: const Text(
            'Ajukan Peminjaman',
            style: TextStyle(
              color: Color(0xFF20252B),
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_selectedVehicle == null) ...[
                    _TypeSelector(
                      selectedType: _selectedType,
                      onChanged: _selectType,
                    ),
                    const SizedBox(height: 14),
                  ],
                  const _FormSectionTitle('Pilih Kendaraan'),
                  const SizedBox(height: 6),
                  if (_selectedVehicle == null)
                    _VehicleDropdownField(
                      future: _vehiclesFuture!,
                      selectedType: _selectedType,
                      onRetry: _reloadVehicles,
                      onChanged: _selectVehicle,
                    )
                  else
                    _SelectedVehicleCard(vehicle: _selectedVehicle!),
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _errorMessage!,
                      style: const TextStyle(
                        color: Color(0xFFD9534F),
                        fontSize: 9,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  const _FormSectionTitle('Waktu Penggunaan'),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: _DateTimeField(
                          label: 'Tanggal Pinjam',
                          value: _borrowDate,
                          icon: Icons.calendar_today_outlined,
                          onTap: () => _pickDate(borrow: true),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _DateTimeField(
                          label: 'Waktu Pinjam',
                          value: _borrowTime,
                          icon: Icons.access_time_outlined,
                          onTap: () => _pickTime(borrow: true),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _DateTimeField(
                          label: 'Tanggal Kembali',
                          value: _returnDate,
                          icon: Icons.calendar_today_outlined,
                          onTap: () => _pickDate(borrow: false),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _DateTimeField(
                          label: 'Waktu Kembali',
                          value: _returnTime,
                          icon: Icons.access_time_outlined,
                          onTap: () => _pickTime(borrow: false),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _ReadOnlyField(
                    label: 'Lokasi Jemput (Opsional)',
                    value: _pickupLocation,
                    placeholder: 'Cari lewat peta atau ketik alamat',
                    icon: Icons.place_outlined,
                    suffixIcon: Icons.map_outlined,
                    onTap: () => _openLocationPicker(jemput: true),
                  ),
                  const SizedBox(height: 12),
                  _ReadOnlyField(
                    label: 'Tujuan',
                    value: _destination,
                    placeholder: 'Cari lewat peta atau ketik alamat',
                    icon: Icons.place_outlined,
                    suffixIcon: Icons.map_outlined,
                    onTap: () => _openLocationPicker(jemput: false),
                  ),
                  // Jarak tempuh dihitung otomatis dari titik jemput dan
                  // tujuan. Nilainya ikut dipakai Driver saat mengisi
                  // pengajuan pengisian, jadi user tidak perlu menghitungnya.
                  if (_jarakTerhitung != null) ...[
                    const SizedBox(height: 8),
                    JarakInfo(jarak: _jarakTerhitung!),
                  ] else if (_destinationTitik != null) ...[
                    // Titik jemput belum dipilih, jadi jaraknya belum bisa
                    // dihitung. Driver memakai jarak ini sebagai panduan
                    // mengisi pengajuan pengisian, jadi User diberi tahu.
                    const SizedBox(height: 8),
                    const Text(
                      'Pilih Lokasi Jemput agar perkiraan jarak tempuh '
                      'tersimpan untuk Driver.',
                      style: TextStyle(
                        color: Color(0xFF8A6D00),
                        fontSize: 8,
                        height: 1.3,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _passengerController,
                    keyboardType: TextInputType.number,
                    decoration: _inputDecoration(
                      labelText: 'Jumlah Penumpang',
                      hintText: '4 orang',
                      prefixIcon: Icons.people_outline,
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Jumlah penumpang wajib diisi';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _purposeController,
                    maxLines: 2,
                    decoration: _inputDecoration(
                      labelText: 'Keperluan',
                      hintText: 'Kegiatan monitoring lapangan',
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Keperluan wajib diisi';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 44,
                    child: ElevatedButton(
                      onPressed: _submit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _primaryBlue,
                        foregroundColor: Colors.white,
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
                      child: const Text('Ajukan Peminjaman'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TypeSelector extends StatelessWidget {
  const _TypeSelector({required this.selectedType, required this.onChanged});

  final VehicleType? selectedType;
  final ValueChanged<VehicleType> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 36,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFE6E8EB),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Expanded(
            child: _TypeButton(
              label: 'Mobil',
              selected: selectedType == VehicleType.mobil,
              onTap: () => onChanged(VehicleType.mobil),
            ),
          ),
          Expanded(
            child: _TypeButton(
              label: 'Motor',
              selected: selectedType == VehicleType.motor,
              onTap: () => onChanged(VehicleType.motor),
            ),
          ),
        ],
      ),
    );
  }
}

class _TypeButton extends StatelessWidget {
  const _TypeButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF0B75D1) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : const Color(0xFF5C6670),
            fontSize: 10,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }
}

class _SelectedVehicleCard extends StatelessWidget {
  const _SelectedVehicleCard({required this.vehicle});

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
          // Foto ditampilkan lewat `VehiclePhoto` supaya gambar mengikuti
          // kendaraan yang dipilih: kalau `photoPath`-nya terisi (foto dari
          // server / hasil unggahan), itu yang ditampilkan; kalau tidak,
          // baru asset bawaan sesuai jenis kendaraan. Sebelumnya kartu ini
          // selalu memakai `Image.asset(vehicle.imageAsset)`, jadi kendaraan
          // dari database — yang foto fallback-nya bervariasi per jenis — bisa
          // menampilkan gambar yang tidak sesuai.
          VehiclePhoto(
            vehicle: vehicle,
            fit: BoxFit.contain,
            width: 70,
            height: 48,
            backgroundColor: const Color(0xFFF1F5F9),
            fallbackIcon: vehicle.type == VehicleType.motor
                ? Icons.two_wheeler
                : Icons.directions_car,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  vehicle.name,
                  style: const TextStyle(
                    color: Color(0xFF20252B),
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${vehicle.code}   ${vehicle.plateNumber}',
                  style: const TextStyle(color: Color(0xFF65707A), fontSize: 8),
                ),
                if (vehicle.capacity != null)
                  Text(
                    'Kapasitas ${vehicle.capacity} orang',
                    style: const TextStyle(
                      color: Color(0xFF65707A),
                      fontSize: 8,
                    ),
                  ),
              ],
            ),
          ),
          const Icon(Icons.check_circle, color: Color(0xFF0B75D1), size: 18),
        ],
      ),
    );
  }
}

class _FormSectionTitle extends StatelessWidget {
  const _FormSectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: const TextStyle(
        color: Color(0xFF20252B),
        fontSize: 10,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _DateTimeField extends StatelessWidget {
  const _DateTimeField({
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: InputDecorator(
        decoration: _inputDecoration(labelText: label, prefixIcon: icon),
        child: Text(
          value,
          style: const TextStyle(color: Color(0xFF2E3742), fontSize: 9),
        ),
      ),
    );
  }
}

class _ReadOnlyField extends StatelessWidget {
  const _ReadOnlyField({
    required this.label,
    required this.value,
    required this.icon,
    this.placeholder,
    this.suffixIcon,
    this.onTap,
    this.enabled = true,
  });

  final String label;
  final String value;
  final IconData icon;

  /// Teks abu-abu yang tampil selama [value] masih kosong.
  final String? placeholder;
  final IconData? suffixIcon;
  final VoidCallback? onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final bool kosong = value.trim().isEmpty;

    Color warna = const Color(0xFF2E3742);
    if (kosong) {
      warna = const Color(0xFF8A949E);
    }
    if (!enabled) {
      warna = const Color(0xFF9AA3AB);
    }

    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: InputDecorator(
        decoration: _inputDecoration(
          labelText: label,
          prefixIcon: icon,
          suffixIcon: suffixIcon ?? Icons.chevron_right,
          enabled: enabled,
        ),
        child: Text(
          kosong ? (placeholder ?? '') : value,
          style: TextStyle(color: warna, fontSize: 9),
        ),
      ),
    );
  }
}

/// Pilihan kendaraan yang datangnya dari database (`kendaraan.php`).
///
/// Memuat data sekali lalu memfilternya sesuai tipe yang dipilih, jadi
/// kendaraan yang tidak ada di server tidak pernah bisa diajukan.
class _VehicleDropdownField extends StatelessWidget {
  const _VehicleDropdownField({
    required this.future,
    required this.selectedType,
    required this.onChanged,
    required this.onRetry,
  });

  final Future<DataResult<List<Vehicle>>> future;
  final VehicleType? selectedType;
  final ValueChanged<Vehicle> onChanged;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DataResult<List<Vehicle>>>(
      future: future,
      builder: (context, snapshot) {
        final DataResult<List<Vehicle>> result = snapshot.hasError
            ? const DataResult<List<Vehicle>>.error(
                'Gagal memuat daftar kendaraan.',
              )
            : snapshot.connectionState == ConnectionState.done
            ? (snapshot.data ?? const DataResult<List<Vehicle>>.empty())
            : const DataResult<List<Vehicle>>.loading();

        if (result.isError) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                result.errorMessage ?? 'Gagal memuat daftar kendaraan.',
                style: const TextStyle(color: Color(0xFFD9534F), fontSize: 9),
              ),
              const SizedBox(height: 6),
              OutlinedButton(
                onPressed: onRetry,
                child: const Text('Muat ulang'),
              ),
            ],
          );
        }

        if (result.isLoading) {
          return const _ReadOnlyField(
            label: 'Pilih Kendaraan',
            value: 'Memuat kendaraan dari server...',
            icon: Icons.directions_car,
            enabled: false,
          );
        }

        final List<Vehicle> kendaraan = (result.data ?? const <Vehicle>[])
            .where(
              (vehicle) =>
                  vehicle.type == selectedType &&
                  vehicle.status == VehicleStatus.tersedia,
            )
            .toList();

        if (kendaraan.isEmpty) {
          return const _ReadOnlyField(
            label: 'Pilih Kendaraan',
            value: 'Kendaraan tidak tersedia',
            icon: Icons.directions_car,
            enabled: false,
          );
        }

        return DropdownButtonFormField<Vehicle>(
          initialValue: null,
          isExpanded: true,
          hint: const Text('Pilih Kendaraan'),
          icon: const Icon(Icons.keyboard_arrow_down, size: 18),
          decoration: _inputDecoration(),
          items: kendaraan
              .map(
                (vehicle) => DropdownMenuItem<Vehicle>(
                  value: vehicle,
                  child: Text(
                    '${vehicle.name} • ${vehicle.code}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
          onChanged: (vehicle) {
            if (vehicle != null) {
              onChanged(vehicle);
            }
          },
        );
      },
    );
  }
}

/// Sheet berisi kolom alamat plus tombol yang langsung membuka aplikasi peta.
class _LocationPickerSheet extends StatefulWidget {
  const _LocationPickerSheet({
    required this.title,
    required this.hint,
    required this.initialValue,
    required this.onSave,
    this.titikAwal,
    this.onSaveTitik,
  });

  final String title;
  final String hint;
  final String initialValue;
  final ValueChanged<String> onSave;

  /// Titik yang sudah pernah dipilih untuk alamat ini, supaya pilihan dari
  /// ketukan peta maupun dari tautan Google Maps tidak hilang begitu sheet
  /// ditutup dan dibuka lagi.
  final TitikLokasi? titikAwal;

  /// Memberi tahu formulir induk titik yang sedang dipilih.
  final ValueChanged<TitikLokasi?>? onSaveTitik;

  @override
  State<_LocationPickerSheet> createState() => _LocationPickerSheetState();
}

class _LocationPickerSheetState extends State<_LocationPickerSheet>
    with WidgetsBindingObserver {
  /// Warna pesan status di bawah kolom alamat.
  static const Color _hijau = Color(0xFF1E9B3B);
  static const Color _biru = Color(0xFF0B75D1);
  static const Color _jingga = Color(0xFFB26A00);

  late final TextEditingController _controller = TextEditingController(
    text: widget.initialValue,
  );

  /// Titik yang sedang ditunjuk di peta; bisa datang dari ketukan di peta,
  /// dari alamat yang diketik, maupun dari clipboard.
  TitikLokasi? _titik;

  /// True selama alamat sedang dicari koordinatnya.
  bool _sedangCari = false;

  /// Pesan status di bawah kolom alamat.
  String? _status;

  /// Warna pesan status.
  Color _warnaStatus = _hijau;

  /// Urutan pencarian terbaru. Hasil pencarian yang sudah kadaluarsa dibuang
  /// supaya tidak menimpa pilihan yang lebih baru.
  int _urutCari = 0;

  /// Tundaan pencarian saat user sedang mengetik, supaya layanan geocoding
  /// tidak diminta satu request untuk tiap huruf.
  Timer? _tundaCari;

  /// Alamat yang terakhir sudah dicari titiknya, untuk menghindari request
  /// dobel dengan teks yang sama.
  String _terakhirDicari = '';

  /// True selama sheet menunggu user kembali dari aplikasi peta luar.
  bool _menungguHasilPeta = false;

  /// Kandidat hasil pencarian yang ditawarkan ke user.
  ///
  /// Hanya dipasang kalau ada lebih dari satu kandidat yang relevan —
  /// tempat yang namanya mirip dengan tempat lain harus dipilih sendiri
  /// oleh user, bukan ditebak oleh aplikasi.
  List<OpsiCari> _opsi = const <OpsiCari>[];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    // Pilihan titik yang tersimpan di formulir didahulukan; kalau belum
    // ada, koordinatnya dicoba dibaca dari isi kolom (biasanya angka
    // mentah hasil ketukan peta).
    _titik = widget.titikAwal ?? TitikLokasi.dariTeks(widget.initialValue);
  }

  @override
  void dispose() {
    _tundaCari?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      return;
    }

    if (_menungguHasilPeta) {
      _menungguHasilPeta = false;
      _tempelHasilPeta();
      return;
    }

    // User bisa saja membuka peta asli tanpa lewat tombol di sheet ini.
    // Selama kolom masih terbuka, tautan peta yang menunggu di clipboard
    // tetap dibuka sendiri; teks biasa tidak disentuh.
    _tempelHasilPeta(hanyaTautan: true);
  }

  void _setorStatus(String teks, {Color warna = _hijau}) {
    if (!mounted) {
      return;
    }

    setState(() {
      _status = teks;
      _warnaStatus = warna;
    });
  }

  /// Memberi tahu formulir induk titik yang sedang dipilih, supaya
  /// pilihan dari peta atau dari tautan tidak hilang saat sheet ditutup.
  void _laporTitik() => widget.onSaveTitik?.call(_titik);

  /// Mengetuk titik di peta: penanda dipasang, alamat dicari sendiri,
  /// lalu nilainya langsung terisi dan tersimpan ke formulir.
  Future<void> _pilihTitik(TitikLokasi titik) async {
    final int urut = ++_urutCari;
    _tundaCari?.cancel();

    setState(() {
      _titik = titik;
      _sedangCari = true;
      _opsi = const <OpsiCari>[];
    });
    _setorStatus('Mencari alamat untuk titik ini...', warna: _biru);

    // Kalau layanan geocoding tidak bisa dijangkau, koordinatnya dipakai
    // sebagai alamat supaya pilihan tetap tersimpan.
    final String alamat = await alamatDariKoordinat(titik) ?? titik.toString();

    if (!mounted || urut != _urutCari) {
      return;
    }

    setState(() => _sedangCari = false);
    _terapkan(alamat, status: 'Lokasi terpilih dan tersimpan otomatis.');
  }

  /// Alamat yang diketik user langsung disimpan ke formulir, sementara
  /// pencarian titiknya ditunda sebentar supaya tidak satu request tiap
  /// huruf. Jadwalnya satu detik karena layanan peta yang gratis
  /// menerima paling banyak satu request per detik.
  void _ketikAlamat(String teks) {
    widget.onSave(teks.trim());

    _tundaCari?.cancel();
    final String kueri = teks.trim();

    // Hasil tempel berupa tautan peta langsung dibuka, tanpa menunggu
    // jeda pencarian — paling sering inilah cara kolom diisi.
    final String? tautan = seragamkanTautan(kueri);
    if (tautan != null && adalahTautanPeta(tautan)) {
      _prosesKetikan(kueri);
      return;
    }

    _tundaCari = Timer(const Duration(milliseconds: 1000), () {
      _tundaCari = null;
      _prosesKetikan(kueri);
    });
  }

  /// Menerjemahkan alamat yang diketik jadi titik di peta.
  ///
  /// Kolom alamatnya tidak diubah — hanya titiknya yang mengikuti, jadi
  /// teks yang diketik user tetap persis seperti yang mereka tulis.
  Future<void> _prosesKetikan(String kueri) async {
    if (!mounted) {
      return;
    }

    if (kueri.isEmpty) {
      // Kolom dikosongkan; titik lama tidak boleh tertinggal.
      setState(() {
        _titik = null;
        _terakhirDicari = '';
        _opsi = const <OpsiCari>[];
      });
      _laporTitik();
      return;
    }

    if (kueri.length < 3 || kueri == _terakhirDicari) {
      return;
    }
    _terakhirDicari = kueri;

    // Tautan peta yang ditempel langsung ke kolom: tautan tidak pernah
    // bisa dijadikan alamat, jadi isinya dibuka sendiri — yang terpakai
    // nama tempat dan koordinatnya, bukan teks tautannya.
    final String? tautan = seragamkanTautan(kueri);
    if (tautan != null && adalahTautanPeta(tautan)) {
      await _bukaTautanKolom(tautan);
      return;
    }

    final int urut = ++_urutCari;
    setState(() {
      _sedangCari = true;
      _opsi = const <OpsiCari>[];
    });
    _setorStatus('Mencari titik untuk alamat yang diketik...', warna: _biru);

    final HasilCari hasil = await cariTitik(kueri);

    if (!mounted || urut != _urutCari) {
      return;
    }

    setState(() {
      _sedangCari = false;
      if (hasil.titik != null) {
        _titik = hasil.titik;
      }

      // Lebih dari satu kandidat berarti tempatnya ambigu; user yang
      // memilih mana yang benar.
      _opsi = hasil.opsi.length > 1 ? hasil.opsi : const <OpsiCari>[];
    });
    _laporTitik();

    _nilaiHasilCari(hasil);
  }

  /// Membuka tautan peta yang ditempel langsung ke kolom alamat.
  ///
  /// Hasil "Bagikan → Salin" di aplikasi peta berupa tautan, bukan alamat,
  /// sehingga pencarian alamat biasa pasti tidak ketemu. Di sini tautannya
  /// dibuka dulu: yang dipakai nama tempatnya, dan titiknya dipasang persis
  /// di koordinat yang tersimpan di dalam tautan.
  Future<void> _bukaTautanKolom(String tautan) async {
    final int urut = ++_urutCari;
    setState(() => _sedangCari = true);
    _setorStatus('Membuka tautan dari peta...', warna: _biru);

    final HasilClipboard hasil = await resolusiTautanPeta(tautan);

    if (!mounted || urut != _urutCari) {
      return;
    }

    setState(() => _sedangCari = false);

    final TitikLokasi? titik = hasil.titik;
    final String? alamat = hasil.alamat;

    if (alamat == null && titik == null) {
      // Bedakan tautan yang tidak bisa diakses (jaringan/ server) dengan
      // tautan yang memang tidak memuat lokasi yang terbaca.
      _setorStatus(_teksGalatTautan(hasil.galat), warna: _jingga);
      return;
    }

    _terapkanDariPeta(alamat ?? titik.toString(), titik);
  }

  /// Menentukan isi kolom dan pesan status dari hasil pencarian titik.
  void _nilaiHasilCari(HasilCari hasil) {
    // Pencarian gagal total (jaringan, layanan dibatasi, jawaban tidak
    // terbaca) bukan berarti tempatnya tidak ada — pesannya dipisah supaya
    // user tidak salah paham dan tahu apa yang harus dilakukan.
    if (hasil.galat != null) {
      _konfirmasiUlangTitik(_titik);
      _setorStatus(_teksGalat(hasil.galat!), warna: _jingga);
      return;
    }

    final TitikLokasi? titik = hasil.titik;

    if (titik == null) {
      _tidakDitemukan();
      return;
    }

    // Kalau tempatnya belum ada di peta manapun, titik perkiraan yang
    // dipasang tetap diberi tanda biar tidak dianggap tepat.
    if (hasil.kurangTepat) {
      _controller.text = '± ${titik.toString()}';
      _controller.selection = TextSelection.collapsed(
        offset: _controller.text.length,
      );
      widget.onSave(_controller.text);
      _setorStatus(
        'Tempat ini belum ada di peta; titik perkiraan dipasang di '
        'area terdekat. Silakan ketuk titik yang benar di peta.',
        warna: _jingga,
      );
      return;
    }

    _setorStatus('Lokasi tersimpan otomatis. Titik peta mengikuti alamat ini.');
  }

  /// Kolom tidak jadi berubah isinya (pencarian dibatalkan atau tempatnya
  /// tidak ketemu sama sekali), dan peta diberi tahu supaya titik yang
  /// sudah terpasang tidak sembunyi.
  ///
  /// Pesannya menawarkan dua jalan keluar yang realistis: alamat lebih
  /// lengkap (layanan peta paling kuat di jalan/ wilayah), atau tentukan
  /// titiknya sendiri di peta. Koordinat tidak dikarang.
  void _tidakDitemukan() {
    _setorStatus(
      'Lokasi tetap tersimpan, tapi tempat ini belum ada di peta. '
      'Coba alamat yang lebih lengkap (tambahkan kelurahan atau kota), '
      'atau ketuk titik yang benar di peta.',
      warna: _jingga,
    );
    _konfirmasiUlangTitik(_titik);
  }

  /// Pesan untuk tiap jenis kegagalan pencarian (bukan karena datanya
  /// tidak ada, tapi karena layanan/ jaringannya).
  String _teksGalat(GalatCari galat) {
    switch (galat) {
      case GalatCari.jaringan:
        return 'Koneksi internet bermasalah, layanan peta belum bisa '
            'dihubungi. Coba cari lagi setelah sinyal pulih.';
      case GalatCari.waktuHabis:
        return 'Layanan peta lambat merespons. Coba cari lagi sebentar '
            'lagi.';
      case GalatCari.dibatasi:
        return 'Layanan peta sedang membatasi permintaan. Tunggu beberapa '
            'detik, lalu cari lagi.';
      case GalatCari.layanan:
        return 'Layanan peta sedang tidak bisa diakses. Coba lagi beberapa '
            'saat lagi.';
      case GalatCari.respons:
        return 'Jawaban layanan peta tidak terbaca. Coba cari lagi.';
    }
  }

  /// Pesan untuk kegagalan membuka tautan Google Maps.
  String _teksGalatTautan(GalatTautan? galat) {
    switch (galat ?? GalatTautan.tidakTerbaca) {
      case GalatTautan.jaringan:
        return 'Koneksi internet bermasalah saat membuka tautan. Coba lagi '
            'setelah sinyal pulih.';
      case GalatTautan.waktuHabis:
        return 'Tautan terlalu lama merespons. Coba buka lagi sebentar '
            'lagi.';
      case GalatTautan.layanan:
        return 'Tautan tidak bisa diakses (ditolak servernya). Salin ulang '
            'lewat Bagikan → Salin di peta, atau ketik nama tempatnya '
            'langsung.';
      case GalatTautan.tidakTerbaca:
        return 'Tautannya tidak memuat lokasi yang bisa dibaca. Salin ulang '
            'lewat Bagikan → Salin di peta, atau ketik nama tempatnya '
            'langsung.';
    }
  }

  /// Mengembalikan penanda peta ke titik [titik] yang sudah diketahui.
  ///
  /// Dipakai setelah kolom alamat diubah lewat kode (bukan lewat peta):
  /// tanpa langkah ini penandanya ikut disembunyikan oleh peta walau
  /// titiknya masih benar.
  void _konfirmasiUlangTitik(TitikLokasi? titik) {
    setState(() {
      _titik = null;
    });
    setState(() {
      _titik = titik;
    });
  }

  /// Menempelkan isi clipboard setelah user kembali dari aplikasi peta,
  /// supaya alamatnya tidak perlu disalin-tempel manual.
  ///
  /// Dengan [hanyaTautan], yang dibaca hanya bila clipboard berisi tautan
  /// peta — dipakai saat user kembali tanpa lewat tombol "Buka di Peta",
  /// supaya teks acak yang kebetulan tersalin tidak mengganti kolom.
  Future<void> _tempelHasilPeta({bool hanyaTautan = false}) async {
    // Tunggu sebentar sampai aplikasi benar-benar kembali fokus, supaya
    // clipboard sudah bisa dibaca.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted) {
      return;
    }

    String isi = await _bacaClipboard();

    if (isi.isEmpty) {
      // Beberapa perangkat baru menulis clipboard sedikit setelah kembali.
      await Future<void>.delayed(const Duration(milliseconds: 1000));
      if (!mounted) {
        return;
      }
      isi = await _bacaClipboard();
    }

    if (!mounted) {
      return;
    }

    final HasilClipboard hasil = isi.isEmpty
        ? const HasilClipboard()
        : bacaClipboard(isi);

    if (hanyaTautan && hasil.tautan == null) {
      return;
    }

    // Tautan Google Maps (termasuk tautan pendek hasil Bagikan) dibuka
    // dulu supaya nama tempat dan koordinatnya bisa dibaca langsung.
    HasilClipboard dariTautan = const HasilClipboard();
    if (hasil.tautan != null && (hasil.alamat == null || hasil.titik == null)) {
      setState(() => _sedangCari = true);
      _setorStatus('Membuka tautan dari peta...', warna: _biru);

      dariTautan = await resolusiTautanPeta(hasil.tautan!);

      if (!mounted) {
        return;
      }
      setState(() => _sedangCari = false);
    }

    final String? alamat = hasil.alamat ?? dariTautan.alamat;
    final TitikLokasi? titik = hasil.titik ?? dariTautan.titik;

    if (alamat == null && titik == null) {
      _setorStatus(
        hasil.tautan != null
            ? 'Tautannya tidak bisa dibuka. Salin ulang lewat Bagikan → '
                  'Salin di peta, atau ketik nama tempatnya langsung.'
            : 'Belum ada lokasi yang bisa dipakai dari clipboard. Di peta: '
                  'tekan titik lokasinya lalu pilih Bagikan → Salin; begitu '
                  'kembali ke sini, lokasinya terpasang otomatis.',
        warna: _jingga,
      );
      return;
    }

    final bool sama =
        alamat == _controller.text.trim() && (titik == null || titik == _titik);
    if (sama) {
      return;
    }

    _terapkanDariPeta(alamat ?? titik.toString(), titik);
  }

  /// Mengisi kolom sekaligus memasang titik dari hasil salinan peta.
  void _terapkanDariPeta(String alamat, TitikLokasi? titik) {
    _terakhirDicari = '';
    _controller.text = alamat;
    _controller.selection = TextSelection.collapsed(offset: alamat.length);
    widget.onSave(alamat);
    _opsi = const <OpsiCari>[];

    if (titik != null) {
      setState(() => _titik = titik);
      _laporTitik();
      _setorStatus(
        'Lokasi ditempel otomatis — titiknya persis seperti di peta.',
      );
      return;
    }

    _setorStatus('Alamat ditempel otomatis dan tersimpan.');
    _prosesKetikan(alamat);
  }

  Future<String> _bacaClipboard() async {
    final ClipboardData? data = await Clipboard.getData(Clipboard.kTextPlain);
    return (data?.text ?? '').trim();
  }

  /// Jalan pintas kalau sinyal "aplikasi kembali" tidak sampai ke observer:
  /// saat kolom disentuh, clipboard yang sudah disalin dari peta tetap
  /// ditempel otomatis.
  void _sentuhKolom() {
    if (_menungguHasilPeta) {
      _menungguHasilPeta = false;
      _tempelHasilPeta();
    }
  }

  /// Mengisi kolom alamat sekaligus menyimpannya ke formulir induk.
  void _terapkan(String nilai, {required String status}) {
    _controller.text = nilai;
    _controller.selection = TextSelection.collapsed(offset: nilai.length);

    _setorStatus(status);
    widget.onSave(nilai);
    _laporTitik();
  }

  Future<void> _openMap() async {
    _menungguHasilPeta = true;

    final bool berhasil = await openMapSearch(_controller.text);

    if (!berhasil && mounted) {
      _menungguHasilPeta = false;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Aplikasi peta tidak ditemukan.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: ConstrainedBox(
        // Dibatasi tingginya lalu digulung kalau layar tidak cukup,
        // misalnya peta dan papan keyboard terbuka bersamaan.
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.title,
                style: const TextStyle(
                  color: Color(0xFF20252B),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Ketuk titik di peta, atau ketik nama tempatnya. Titik dan '
                'alamatnya mengikuti otomatis lalu tersimpan, tanpa perlu '
                'salin-menyalin.',
                style: const TextStyle(color: Color(0xFF77818B), fontSize: 9),
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: PetaPemilihLokasi(
                  titikAwal: _titik,
                  onPicked: _pilihTitik,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _controller,
                textInputAction: TextInputAction.search,
                onChanged: _ketikAlamat,
                onSubmitted: (teks) {
                  _tundaCari?.cancel();
                  _prosesKetikan(teks.trim());
                },
                onTap: _sentuhKolom,
                decoration: InputDecoration(
                  hintText: widget.hint,
                  prefixIcon: const Icon(
                    Icons.place_outlined,
                    size: 17,
                    color: Color(0xFF7D8791),
                  ),
                ),
              ),
              if (_status != null) _barisStatus(_status!),
              if (_opsi.isNotEmpty) _daftarPilihan(),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _openMap,
                icon: const Icon(Icons.map_outlined, size: 17),
                label: const Text('Buka di Peta'),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 40,
                child: ElevatedButton(
                  onPressed: () {
                    widget.onSave(_controller.text.trim());
                    _laporTitik();
                    Navigator.of(context).pop();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0B75D1),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: const Text('Simpan'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Satu kandidat dipilih user: titik dipasang di koordinat kandidat itu,
  /// peta berpindah ke sana, dan namanya masuk ke kolom alamat sekaligus
  /// tersimpan ke formulir.
  void _pilihOpsi(OpsiCari opsi) {
    _tundaCari?.cancel();
    _terakhirDicari = '';

    _terapkan(
      opsi.teks,
      status: 'Lokasi terpilih dari daftar hasil pencarian.',
    );
    setState(() {
      _titik = opsi.titik;
      _opsi = const <OpsiCari>[];
    });
    _laporTitik();
  }

  /// Daftar kandidat hasil pencarian; ditampilkan hanya kalau ada lebih
  /// dari satu, misalnya saat nama tempatnya mirip dengan tempat lain.
  Widget _daftarPilihan() {
    final List<Widget> baris = <Widget>[
      const Padding(
        padding: EdgeInsets.fromLTRB(10, 6, 10, 2),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            'Hasil pencarian — pilih lokasi yang benar',
            style: TextStyle(fontSize: 10, color: Color(0xFF7D8791)),
          ),
        ),
      ),
    ];

    for (int i = 0; i < _opsi.length; i++) {
      if (i > 0) {
        baris.add(const Divider(height: 1, color: Color(0xFFF0F2F5)));
      }

      final OpsiCari opsi = _opsi[i];
      baris.add(
        InkWell(
          onTap: () => _pilihOpsi(opsi),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.place_outlined,
                  size: 15,
                  color: Color(0xFF7D8791),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        opsi.teks,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF263238),
                        ),
                      ),
                      if (opsi.wilayah.isNotEmpty)
                        Text(
                          opsi.wilayah,
                          style: const TextStyle(
                            fontSize: 10,
                            color: Color(0xFF7D8791),
                          ),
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

    return Container(
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        border: Border.all(color: const Color(0xFFE1E5E9)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 170),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: baris),
        ),
      ),
    );
  }

  /// Penanda status di bawah kolom alamat: sedang mencari titik, lokasi
  /// sudah tersimpan otomatis, atau peringatan kalau titik belum ketemu.
  Widget _barisStatus(String teks) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_sedangCari)
          SizedBox(
            width: 13,
            height: 13,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: _warnaStatus,
            ),
          )
        else
          Icon(
            _warnaStatus == _hijau
                ? Icons.check_circle_outline
                : Icons.info_outline,
            size: 14,
            color: _warnaStatus,
          ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            teks,
            style: TextStyle(
              color: _warnaStatus,
              fontSize: 9,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}

InputDecoration _inputDecoration({
  String? labelText,
  String? hintText,
  IconData? prefixIcon,
  IconData? suffixIcon,
  bool enabled = true,
}) {
  return InputDecoration(
    labelText: labelText,
    hintText: hintText,
    labelStyle: const TextStyle(
      color: Color(0xFF20252B),
      fontSize: 9,
      fontWeight: FontWeight.w600,
    ),
    floatingLabelStyle: const TextStyle(color: Color(0xFF0B75D1), fontSize: 9),
    hintStyle: const TextStyle(color: Color(0xFF8A949E), fontSize: 9),
    prefixIcon: prefixIcon == null
        ? null
        : Icon(prefixIcon, size: 17, color: const Color(0xFF7D8791)),
    suffixIcon: suffixIcon == null
        ? null
        : Icon(suffixIcon, color: const Color(0xFF7D8791)),
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
    filled: true,
    fillColor: Colors.white,
    enabled: enabled,
    border: _border(),
    enabledBorder: _border(),
    disabledBorder: _border(color: const Color(0xFFE6E9EC)),
    focusedBorder: _border(color: const Color(0xFF0B75D1)),
  );
}

InputBorder _border({Color color = const Color(0xFFDCE1E6)}) {
  return OutlineInputBorder(
    borderRadius: BorderRadius.circular(8),
    borderSide: BorderSide(color: color),
  );
}
