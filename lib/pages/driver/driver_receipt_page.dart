import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../models/driver_task.dart';
import '../../models/fueling_request.dart';
import '../../services/api_fueling_request_service.dart';
import '../../state/auth_state.dart';
import '../../state/driver_task_state.dart';
import '../../utils/constants.dart';
import '../../utils/driver_identity.dart';
import '../../widgets/driver_ui.dart';
import '../../widgets/photo_picker_field.dart';
import 'driver_trip_page.dart';

/// Layar unggah bukti struk pembelian BBM / daya listrik setelah pengajuan
/// disetujui oleh Admin.
///
/// Mendukung pengajuan berbasis penugasan ([task]) maupun pengajuan pengisian
/// energi mandiri ([request] tanpa penugasan).
class DriverReceiptPage extends StatefulWidget {
  const DriverReceiptPage({super.key, this.task, this.request})
    : assert(task != null || request != null);

  final DriverTask? task;
  final FillingRequest? request;

  @override
  State<DriverReceiptPage> createState() => _DriverReceiptPageState();
}

class _DriverReceiptPageState extends State<DriverReceiptPage> {
  XFile? _file;
  bool _saving = false;
  String? _error;

  Future<void> _choose() async {
    final ImageSource? sumber = await _pilihSumber();
    if (sumber == null || !mounted) {
      return;
    }

    final XFile? picked = await ImagePicker().pickImage(
      source: sumber,
      maxWidth: 1600,
    );
    if (picked != null && mounted) {
      setState(() {
        _file = picked;
        _error = null;
      });
    }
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
            'Bukti Struk Pembelian',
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

  Future<void> _submit() async {
    if (_file == null) {
      setState(() => _error = 'Foto bukti struk pembelian wajib diunggah.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final DriverTaskState driverState = DriverTaskStateScope.of(context);
    final AuthState? auth = AuthStateScope.maybeOf(context);
    final ({String kdDriver, String kdUser, String nama, String noTelp})
    identitas = driverIdentity(context);

    final String kdUser = identitas.kdUser.isNotEmpty
        ? identitas.kdUser
        : (auth?.kdUser ?? '');
    final DriverTask? task = widget.task;
    final FillingRequest? request =
        widget.request ??
        (task != null ? driverState.requestOf(task.kdPeminjaman) : null);

    try {
      final List<int> bytes = await _file!.readAsBytes();
      final String name =
          'struk_${DateTime.now().millisecondsSinceEpoch}.jpg';

      final DataResult<String> upload =
          await ApiFuelingRequestService.create().unggahFoto(
            bytes: bytes,
            filename: name,
            kdUser: kdUser,
            kdPeminjaman: task?.kdPeminjaman ?? request?.kdPeminjaman ?? '',
            jenis: 'foto_struk',
          );

      if (!mounted) {
        return;
      }

      if (upload.isError || upload.data == null) {
        setState(() {
          _saving = false;
          _error = upload.errorMessage ?? 'Bukti struk gagal diunggah.';
        });
        return;
      }

      final String? error = await driverState.saveReceipt(
        task: task,
        request: request,
        fotoStruk: upload.data!,
      );

      if (!mounted) {
        return;
      }

      if (error != null) {
        setState(() {
          _saving = false;
          _error = error;
        });
        return;
      }

      if (task != null) {
        final DriverTask terbaru = driverState.tasks.firstWhere(
          (DriverTask t) => t.kdPeminjaman == task.kdPeminjaman,
          orElse: () => task,
        );
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => DriverTripPage(task: terbaru),
          ),
        );
      } else {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Bukti struk pembelian berhasil disimpan.'),
            ),
          );
        Navigator.of(context).pop(true);
      }
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        _error = 'Gagal memproses foto bukti struk. Coba lagi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final DriverTaskState? state = DriverTaskStateScope.maybeOf(context);
    final DriverTask? task = widget.task;
    final FillingRequest? request =
        widget.request ??
        (task != null ? state?.requestOf(task.kdPeminjaman) : null);

    final bool isListrik =
        request?.isListrik ?? (task?.listrik ?? false);
    final String namaKendaraan =
        (request?.namaKendaraan ?? '').isNotEmpty
            ? request!.namaKendaraan!
            : (task != null
                  ? (task.namaKendaraan.isEmpty
                        ? task.vehicleName
                        : task.namaKendaraan)
                  : '-');
    final String plat = (request?.plat ?? '').isNotEmpty
        ? request!.plat!
        : (task != null
              ? (task.plat.isEmpty ? task.plateNumber : task.plat)
              : '-');

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const DriverAppBar(judul: 'Bukti Struk Pembelian'),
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
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (_error != null) ...<Widget>[
                Text(
                  _error!,
                  style: const TextStyle(color: AppColors.danger, fontSize: 9.5),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              DriverPrimaryButton(
                label: task != null
                    ? 'Simpan & Lanjut Perjalanan'
                    : 'Simpan Bukti Struk',
                ikon: task != null
                    ? Icons.play_arrow_rounded
                    : Icons.check_rounded,
                busy: _saving,
                onPressed: _submit,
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
            Container(
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                color: const Color(0xFFE3F5EA),
                borderRadius: BorderRadius.circular(AppRadius.large),
                border: Border.all(color: const Color(0xFFBBE6CB)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 20,
                    color: Color(0xFF14803C),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Text(
                          'Pengajuan Disetujui Admin',
                          style: TextStyle(
                            color: Color(0xFF14803C),
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          task != null
                              ? 'Silakan masukkan foto bukti struk pembelian '
                                    '${isListrik ? "daya listrik" : "BBM"} '
                                    'sebelum memulai perjalanan.'
                              : 'Silakan masukkan foto bukti struk pembelian '
                                    '${isListrik ? "daya listrik" : "BBM"} '
                                    'untuk menyelesaikan pengisian.',
                          style: const TextStyle(
                            color: Color(0xFF166534),
                            fontSize: 9.5,
                            height: 1.35,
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
                  const DriverCardTitle('Ringkasan Pengajuan'),
                  const SizedBox(height: AppSpacing.lg),
                  if (task != null)
                    DriverInfoRow(
                      label: 'No. Peminjaman',
                      nilai: '#${task.kdPeminjaman}',
                    ),
                  if (request != null && request.kdPengisian.isNotEmpty)
                    DriverInfoRow(
                      label: 'Kode Pengisian',
                      nilai: request.kdPengisian,
                    ),
                  DriverInfoRow(
                    label: 'Kendaraan',
                    nilai: plat == '-' ? namaKendaraan : '$namaKendaraan ($plat)',
                  ),
                  DriverInfoRow(
                    label: 'Jenis Energi',
                    nilai: isListrik ? 'Daya Listrik' : 'BBM',
                  ),
                  if (request != null && request.jenisBbm.isNotEmpty)
                    DriverInfoRow(label: 'Jenis BBM', nilai: request.jenisBbm),
                  if (request?.kebutuhan != null)
                    DriverInfoRow(
                      label: 'Jumlah',
                      nilai:
                          '${request!.kebutuhan} ${request.satuanKebutuhan}',
                    ),
                  if (request != null &&
                      request.rupiah != null &&
                      request.rupiah! > 0)
                    DriverInfoRow(
                      label: 'Estimasi Biaya',
                      nilai: request.rupiahLabel,
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            DriverCard(
              anak: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const DriverCardTitle('Foto Bukti Struk'),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Unggah foto struk pembelian ${isListrik ? "pengisian daya" : "BBM"} '
                    'yang jelas agar dapat diperiksa Admin.',
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 9,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  PhotoPickerField(
                    file: _file,
                    onTap: _choose,
                    tinggi: 180,
                    garisPutus: true,
                    placeholderIcon: Icons.receipt_long_rounded,
                    placeholderTitle: 'Upload foto bukti struk',
                    placeholderSubtitle:
                        'Ambil foto struk pembelian atau pilih dari galeri',
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
        ),
      ),
    );
  }
}
