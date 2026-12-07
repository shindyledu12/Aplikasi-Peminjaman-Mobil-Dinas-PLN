import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../models/driver_task.dart';
import '../../models/fueling_request.dart';
import '../../models/vehicle.dart';
import '../../services/api_fueling_request_service.dart';
import '../../state/auth_state.dart';
import '../../state/driver_task_state.dart';
import '../../utils/constants.dart';
import '../../utils/perjalanan_live.dart';
import '../../widgets/driver_ui.dart';
import '../../widgets/photo_picker_field.dart';
import 'driver_trip_summary_page.dart';

/// Layar konfirmasi sebelum Driver menutup perjalanan.
///
/// Driver memeriksa ringkasan perjalanan: waktu mulai, waktu selesai, jarak
/// tempuh, dan durasi. Odometer awal dan akhir tidak perlu diketik; keduanya
/// terisi otomatis dari catatan perjalanan dan jarak tempuh yang sudah
/// dihitung selama perjalanan berjalan. Setelah menekan "Selesaikan
/// Perjalanan", data disimpan dan peminjaman berubah menjadi selesai.
class DriverTripConfirmPage extends StatefulWidget {
  const DriverTripConfirmPage({super.key, required this.task});

  final DriverTask task;
  @override
  State<DriverTripConfirmPage> createState() => _DriverTripConfirmPageState();
}

class _DriverTripConfirmPageState extends State<DriverTripConfirmPage> {
  final TextEditingController _keteranganController = TextEditingController();

  /// Foto struk atau bukti odometer.
  ///
  /// Disimpan sebagai [XFile] supaya preview-nya bisa ditampilkan tanpa
  /// membaca berkas berulang kali.
  XFile? _fotoStruk;

  bool _menyimpan = false;
  String? _error;

  /// Timer penghitung jarak tempuh dan durasi, sama seperti layar
  /// perjalanan supaya angkanya terlihat berjalan.
  Timer? _detak;

  @override
  void initState() {
    super.initState();

    _detak = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _detak?.cancel();
    _keteranganController.dispose();
    super.dispose();
  }

  /// Penugasan terbaru dari state bersama.
  ///
  /// Halaman ini sering dibuka dengan salinan lama — misalnya dari layar
  /// perjalanan yang dibuka sebelum "Mulai Perjalanan" ditekan. Catatan
  /// perjalanan (waktu berangkat, odometer) baru ada setelah perjalanan
  /// dimulai, jadi tugas dibaca ulang dari state supaya ringkasan terisi
  /// otomatis. Kalau state tidak tersedia, salinan lama tetap dipakai.
  DriverTask get _task {
    final DriverTaskState? state = DriverTaskStateScope.maybeOf(context);
    if (state == null) {
      return widget.task;
    }

    return state.tasks.firstWhere(
      (DriverTask t) => t.kdPeminjaman == widget.task.kdPeminjaman,
      orElse: () => widget.task,
    );
  }

  /// Waktu berangkat dari catatan perjalanan di server.
  DateTime? get _berangkat => PerjalananLive.waktuServer(
    _task.perjalanan?.tanggalBerangkat,
    _task.perjalanan?.jamBerangkat,
  );

  /// Odometer awal dari catatan perjalanan; 0 kalau belum tercatat.
  double get _kmAwal => _task.perjalanan?.kmAwal ?? 0;

  /// Jarak tempuh otomatis.
  ///
  /// Pakai catatan odometer bila perjalanan sudah punya angka akhirnya.
  /// Selain itu, jarak diperkirakan dari waktu berjalan dan panjang rute
  /// seperti yang tampil di layar perjalanan.
  double get _jarak {
    if (_task.jarakKm != null && _task.jarakKm! > 0) {
      return _task.jarakKm!;
    }

    final double? tercatat = _task.perjalanan?.jarakTempuh;
    if (tercatat != null && tercatat > 0) {
      return tercatat;
    }

    return PerjalananLive.jarakTempuh(
      berangkat: _berangkat,
      jarakRute: _task.jarakKm,
    );
  }

  /// Odometer akhir otomatis: odometer awal ditambah jarak tempuh.
  double get _kmAkhir => _kmAwal + _jarak;

  /// Durasi perjalanan dalam format "HH:MM:SS".
  String get _durasi {
    final String hasil = PerjalananLive.durasi(berangkat: _berangkat);
    return hasil.isEmpty ? '-' : hasil;
  }

  /// Perkiraan waktu selesai, yaitu waktu sekarang.
  ///
  /// Perjalanan belum ditutup selama halaman ini terbuka, jadi angkanya
  /// berjalan mengikuti detak yang sama dengan durasi. Waktu inilah yang
  /// dikirim ke server ketika Driver menekan "Selesaikan Perjalanan".
  String get _waktuSelesai {
    final DateTime sekarang = DateTime.now();
    return '${_formatTanggal(sekarang)}, ${_formatJamDetik(sekarang)}';
  }

  Future<void> _selesai() async {
    setState(() {
      _error = null;
      _menyimpan = true;
    });

    // Angka odometer tidak diketik Driver; keduanya dihitung otomatis dari
    // catatan perjalanan dan jarak tempuhnya.
    final double awal = _kmAwal;
    final double akhir = _kmAkhir;

    // Bukti struk diunggah ke server lebih dulu, lalu nama berkasnya yang
    // ikut disimpan. Jadi bukti ini bisa dilihat Admin dan peminjam dari
    // perangkat lain, bukan hanya tersimpan di HP Driver.
    String? namaStruk;
    if (_fotoStruk != null) {
      namaStruk = await _unggahStruk();
      if (!mounted) {
        return;
      }
      if (namaStruk == null) {
        setState(() {
          _menyimpan = false;
          _error = 'Bukti struk gagal diunggah. Coba lagi.';
        });
        return;
      }
    }

    if (!mounted) {
      return;
    }

    final DriverTaskState state = DriverTaskStateScope.of(context);
    final DateTime sekarang = DateTime.now();
    final String? strukTersimpan =
        state.requestOf(widget.task.kdPeminjaman)?.fotoStruk;

    final String? error = await state.completeTrip(
      task: widget.task,
      kmAwal: awal,
      kmAkhir: akhir,
      tanggal: _formatTanggal(sekarang),
      jam: _formatJam(sekarang),
      keterangan: _keteranganController.text.trim(),
      fotoStruk: namaStruk ?? strukTersimpan,
    );

    if (!mounted) {
      return;
    }
    setState(() => _menyimpan = false);

    if (error != null) {
      setState(() => _error = error);
      return;
    }

    // Ke layar ringkasan perjalanan.
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => DriverTripSummaryPage(
          task: widget.task,
          kmAwal: awal,
          kmAkhir: akhir,
          jarak: akhir - awal,
        ),
      ),
    );
  }

  /// Mengunggah bukti struk ke server dan mengembalikan nama berkasnya.
  Future<String?> _unggahStruk() async {
    final XFile? file = _fotoStruk;
    if (file == null) {
      return null;
    }

    // Kode akun diambil sebelum jeda async, supaya context tidak dipakai
    // setelah widget dilepas.
    final String kdUser = AuthStateScope.maybeOf(context)?.kdUser ?? '';

    try {
      final List<int> bytes = await file.readAsBytes();
      final String nama =
          'foto_struk_${DateTime.now().millisecondsSinceEpoch}.jpg';

      final DataResult<String> hasil = await ApiFuelingRequestService.create()
          .unggahFoto(
            bytes: bytes,
            filename: nama,
            kdUser: kdUser,
            kdPeminjaman: widget.task.kdPeminjaman,
            jenis: 'foto_struk',
          );

      if (hasil.isError) {
        return null;
      }
      return hasil.data;
    } catch (_) {
      return null;
    }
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
      _fotoStruk = file;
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
            'Bukti Struk',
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

  static String _formatTanggal(DateTime waktu) =>
      '${waktu.year}-${waktu.month.toString().padLeft(2, '0')}-'
      '${waktu.day.toString().padLeft(2, '0')}';

  static String _formatJam(DateTime waktu) =>
      '${waktu.hour.toString().padLeft(2, '0')}:'
      '${waktu.minute.toString().padLeft(2, '0')}';

  static String _formatJamDetik(DateTime waktu) =>
      '${waktu.hour.toString().padLeft(2, '0')}:'
      '${waktu.minute.toString().padLeft(2, '0')}:'
      '${waktu.second.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final DriverTask task = _task;
    final DriverTaskState? state = DriverTaskStateScope.maybeOf(context);
    final FillingRequest? request = state?.requestOf(task.kdPeminjaman);
    final bool adaPengajuanDisetujui =
        request != null && (request.disetujui || request.selesai);
    final bool sudahUploadStruk = request?.punyaFotoStruk ?? false;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const DriverAppBar(judul: 'Selesaikan Perjalanan'),
      // Tombol aksi ditahan di bawah supaya selalu terlihat, walaupun formnya
      // panjang.
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageHorizontal,
            AppSpacing.md,
            AppSpacing.pageHorizontal,
            AppSpacing.pageBottom,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              // Pesan galat ditanil di atas tombol supaya selalu terlihat,
              // walaupun formnya panjang.
              if (_error != null) ...<Widget>[
                Text(
                  _error!,
                  style: const TextStyle(color: AppColors.danger, fontSize: 9),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              DriverPrimaryButton(
                label: 'Selesaikan Perjalanan',
                ikon: Icons.flag_rounded,
                busy: _menyimpan,
                onPressed: _selesai,
              ),
            ],
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageHorizontal,
            AppSpacing.xl,
            AppSpacing.pageHorizontal,
            AppSpacing.pageBottom,
          ),
          children: <Widget>[
            DriverCard(
              anak: Row(
                children: <Widget>[
                  Container(
                    width: 52,
                    height: 38,
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(AppRadius.small),
                    ),
                    child: Icon(
                      task.vehicleType == VehicleType.motor
                          ? Icons.two_wheeler
                          : Icons.directions_car_rounded,
                      color: AppColors.primary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xl),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          '#${task.kdPeminjaman}',
                          style: const TextStyle(
                            color: AppColors.textStrong,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          task.jenisTugas.isEmpty
                              ? 'Pengantaran Dokumen'
                              : task.jenisTugas,
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 8.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            DriverCard(
              anak: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const DriverCardTitle('Ringkasan Perjalanan'),
                  const SizedBox(height: AppSpacing.lg),
                  DriverInfoRow(
                    label: 'Waktu Mulai',
                    nilai: task.perjalanan?.waktuMulai ?? '-',
                  ),
                  DriverInfoRow(label: 'Waktu Selesai', nilai: _waktuSelesai),
                  DriverInfoRow(label: 'Durasi', nilai: _durasi),
                  const SizedBox(height: AppSpacing.sm),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm + 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(AppRadius.medium),
                      border: Border.all(color: const Color(0xFFD5E6FA)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        const Text(
                          'Total Kilometer',
                          style: TextStyle(
                            color: AppColors.textStrong,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '${_jarak.toStringAsFixed(1)} km',
                          style: const TextStyle(
                            color: AppColors.primary,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  TextField(
                    controller: _keteranganController,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: 'Keterangan (opsional)',
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: const EdgeInsets.all(AppSpacing.md),
                      border: _border(),
                      enabledBorder: _border(),
                      focusedBorder: _border(fokus: true),
                      labelStyle: const TextStyle(fontSize: 9.5),
                    ),
                  ),
                  if (adaPengajuanDisetujui && sudahUploadStruk) ...<Widget>[
                    const SizedBox(height: AppSpacing.xl),
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE3F5EA),
                        borderRadius: BorderRadius.circular(AppRadius.medium),
                        border: Border.all(color: const Color(0xFFBBE6CB)),
                      ),
                      child: const Row(
                        children: <Widget>[
                          Icon(
                            Icons.check_circle_rounded,
                            size: 16,
                            color: Color(0xFF14803C),
                          ),
                          SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              'Bukti struk pembelian BBM/daya sudah diunggah.',
                              style: TextStyle(
                                color: Color(0xFF166534),
                                fontSize: 9,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else if (adaPengajuanDisetujui) ...<Widget>[
                    const SizedBox(height: AppSpacing.xl),
                    const DriverCardTitle('Bukti Struk'),
                    const SizedBox(height: AppSpacing.sm),
                    const Text(
                      'Unggah foto bukti struk pembelian BBM atau daya.',
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 8.5,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Foto diunggah ke server, jadi bisa dilihat Admin dari '
                      'perangkat lain.',
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 8.5,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    PhotoPickerField(
                      file: _fotoStruk,
                      placeholderIcon: Icons.receipt_long_rounded,
                      onTap: _pilihFoto,
                      tinggi: 120,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static OutlineInputBorder _border({bool fokus = false}) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(AppRadius.small),
    borderSide: BorderSide(
      color: fokus ? AppColors.primary : AppColors.border,
      width: fokus ? 1.4 : 1,
    ),
  );
}

