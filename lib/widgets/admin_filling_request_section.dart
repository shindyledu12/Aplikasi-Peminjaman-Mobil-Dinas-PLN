import 'package:flutter/material.dart';

import '../../models/fueling_request.dart';
import '../../state/admin_filling_state.dart';
import '../../utils/constants.dart';
import 'admin_loan_detail_widgets.dart';

/// Bagian pengajuan pengisian di halaman Detail Peminjaman Admin.
///
/// Menampilkan pengajuan yang dikirim Driver beserta foto indikator dan foto
/// odometer, lalu memberi Admin tombol "Setujui Pengisian" dan "Tolak
/// Pengajuan".
///
/// Status peminjaman tidak diubah oleh bagian ini. Pengajuan pengisian dan
/// status perjalanan adalah dua hal terpisah: menyetujui pengisian hanya
/// membuka tombol "Mulai Perjalanan" untuk Driver, belum membuat perjalanan
/// berjalan.
class AdminFillingRequestSection extends StatefulWidget {
  const AdminFillingRequestSection({
    super.key,
    required this.kdPeminjaman,
    required this.borrowerName,
    required this.vehicleName,
    required this.plateNumber,
    this.driverName,
  });

  final String kdPeminjaman;
  final String borrowerName;
  final String vehicleName;
  final String plateNumber;
  final String? driverName;

  @override
  State<AdminFillingRequestSection> createState() =>
      _AdminFillingRequestSectionState();
}

class _AdminFillingRequestSectionState
    extends State<AdminFillingRequestSection> {
  bool _sudahMuat = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (_sudahMuat) {
      return;
    }
    _sudahMuat = true;

    // Pengajuan dimuat satu kali saat halaman dibuka. Setelah Admin
    // menyetujui atau menolak, state-nya dimuat ulang sendiri.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        AdminFillingStateScope.maybeOf(context)?.load();
      }
    });
  }

  /// Peringatan kalau backend belum mendukung aksi Driver.
  ///
  /// Tanpa peringatan ini, Admin mengira tidak ada pengajuan yang masuk,
  /// padahal Driver sudah mengirimkannya.
  Widget _peringatan(BuildContext context) {
    final AdminFillingState? state = AdminFillingStateScope.maybeOf(context);
    if (state == null || !state.serverBelumSiap) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF9DB),
            borderRadius: BorderRadius.circular(AppRadius.small),
            border: Border.all(color: const Color(0xFFF0E0A0)),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(
                Icons.info_outline_rounded,
                size: 14,
                color: Color(0xFF8A6D00),
              ),
              SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Pengajuan pengisian Driver belum bisa dimuat. Backend belum '
                  'punya endpoint alur_driver.php, jadi pengajuan yang dikirim '
                  'Driver belum terlihat di sini.',
                  style: TextStyle(
                    color: Color(0xFF6B5300),
                    fontSize: 8,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final AdminFillingState? state = AdminFillingStateScope.maybeOf(context);
    if (state == null) {
      return const SizedBox.shrink();
    }

    final FillingRequest? request = state.byPeminjaman(widget.kdPeminjaman);
    if (request == null) {
      // Belum ada pengajuan. Peringatan tetap ditampilkan supaya Admin tahu
      // kenapa pengajuannya tidak terlihat.
      return _peringatan(context);
    }

    final bool memproses = state.memproses == request.kdPengisian;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SizedBox(height: 16),
        AdminInfoCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const Expanded(
                    child: Text(
                      'Pengajuan Pengisian Driver',
                      style: TextStyle(
                        color: AppColors.textStrong,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  _StatusChip(status: request.status),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              _Baris(
                label: 'Driver',
                value: request.namaDriver ?? widget.driverName ?? '-',
              ),
              _Baris(
                label: 'Peminjam',
                value: request.namaPeminjam ?? widget.borrowerName,
              ),
              _Baris(
                label: 'Kendaraan',
                value: '${widget.vehicleName} (${widget.plateNumber})',
              ),
              _Baris(label: 'Jenis Energi', value: request.energi.label),
              if (request.jenisBbm.isNotEmpty)
                _Baris(label: 'Jenis BBM', value: request.jenisBbm),
              if (request.kebutuhan != null)
                _Baris(
                  label: request.energi == EnergyKind.listrik
                      ? 'Kebutuhan Daya'
                      : 'Jumlah Diajukan',
                  value: '${request.kebutuhan} ${request.satuanKebutuhan}',
                ),
              if (request.indikator != null)
                _Baris(
                  label: request.energi == EnergyKind.listrik
                      ? 'Persentase Daya'
                      : 'Sisa BBM',
                  value: '${request.indikator!.toStringAsFixed(0)}%',
                ),
              if (request.catatan.isNotEmpty)
                _Baris(label: 'Catatan Driver', value: request.catatan),
              _Baris(label: 'Tanggal', value: request.tanggal),

              // Dua foto punya fungsi berbeda, jadi ditampilkan terpisah.
              const SizedBox(height: AppSpacing.lg),
              _Foto(
                judul: 'Foto Indikator',
                namaFile: request.fotoIndikator ?? request.foto,
                kosong: 'Belum ada foto indikator',
              ),
              if (request.fotoStruk != null &&
                  request.fotoStruk!.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                _Foto(
                  judul: 'Bukti Struk',
                  namaFile: request.fotoStruk,
                  kosong: 'Belum ada bukti struk',
                ),
              ],

              if (request.catatanAdmin != null &&
                  request.catatanAdmin!.isNotEmpty) ...<Widget>[
                const SizedBox(height: AppSpacing.md),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFDECEC),
                    borderRadius: BorderRadius.circular(AppRadius.small),
                  ),
                  child: Text(
                    'Alasan penolakan: ${request.catatanAdmin}',
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 8.5,
                      height: 1.35,
                    ),
                  ),
                ),
              ],

              if (request.menunggu) ...<Widget>[
                const SizedBox(height: AppSpacing.xl),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: SizedBox(
                        height: 38,
                        child: OutlinedButton(
                          onPressed: memproses
                              ? null
                              : () => _tolak(context, state, request),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.danger,
                            side: const BorderSide(color: AppColors.danger),
                            padding: EdgeInsets.zero,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                AppRadius.small,
                              ),
                            ),
                            textStyle: const TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          child: const Text('Tolak Pengajuan'),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: SizedBox(
                        height: 38,
                        child: ElevatedButton(
                          onPressed: memproses
                              ? null
                              : () => _setujui(context, state, request),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: EdgeInsets.zero,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                AppRadius.small,
                              ),
                            ),
                            textStyle: const TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          child: const Text('Setujui Pengisian'),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _setujui(
    BuildContext context,
    AdminFillingState state,
    FillingRequest request,
  ) async {
    final String? error = await state.approve(request.kdPengisian);
    if (!context.mounted) {
      return;
    }
    _notify(
      context,
      error ??
          'Pengajuan pengisian disetujui. Driver dapat memulai perjalanan.',
    );
  }

  Future<void> _tolak(
    BuildContext context,
    AdminFillingState state,
    FillingRequest request,
  ) async {
    final String? alasan = await _tanyaAlasan(context);
    if (alasan == null || alasan.trim().isEmpty) {
      return;
    }

    final String? error = await state.reject(request.kdPengisian, alasan);
    if (!context.mounted) {
      return;
    }
    _notify(
      context,
      error ?? 'Pengajuan ditolak. Driver menerima notifikasi penolakan.',
    );
  }

  /// Meminta alasan penolakan dari Admin.
  ///
  /// Alasannya wajib, supaya Driver tahu apa yang harus diperbaiki sebelum
  /// mengirim ulang pengajuan.
  Future<String?> _tanyaAlasan(BuildContext context) {
    final TextEditingController controller = TextEditingController();

    return showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text(
          'Alasan Penolakan',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        content: TextField(
          controller: controller,
          maxLines: 3,
          autofocus: true,
          decoration: InputDecoration(
            hintText: 'Contoh: foto indikator kurang jelas, mohon diulang',
            filled: true,
            fillColor: Colors.white,
            contentPadding: const EdgeInsets.all(12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: AppColors.border),
            ),
            labelStyle: const TextStyle(fontSize: 9.5),
            hintStyle: const TextStyle(fontSize: 9.5),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Batal', style: TextStyle(fontSize: 10)),
          ),
          ElevatedButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text('Tolak', style: TextStyle(fontSize: 10)),
          ),
        ],
      ),
    );
  }

  void _notify(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

/// Chip status pengajuan.
class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final FillingRequestStatus status;

  @override
  Widget build(BuildContext context) {
    final Color warna = switch (status) {
      FillingRequestStatus.menunggu => const Color(0xFFB26A00),
      FillingRequestStatus.disetujui => AppColors.successText,
      FillingRequestStatus.ditolak => AppColors.danger,
      FillingRequestStatus.selesai => AppColors.successText,
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: warna.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          color: warna,
          fontSize: 7.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Baris "label: nilai".
class _Baris extends StatelessWidget {
  const _Baris({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.textSubtle,
                fontSize: 8.5,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                color: AppColors.textStrong,
                fontSize: 8.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tampilan satu foto bukti.
class _Foto extends StatelessWidget {
  const _Foto({
    required this.judul,
    required this.namaFile,
    required this.kosong,
  });

  final String judul;
  final String? namaFile;
  final String kosong;

  @override
  Widget build(BuildContext context) {
    final String? file = namaFile;
    final bool ada = file != null && file.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          judul,
          style: const TextStyle(
            color: AppColors.textSubtle,
            fontSize: 8,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Container(
          height: 74,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.surfaceMuted,
            borderRadius: BorderRadius.circular(AppRadius.small),
            border: Border.all(color: AppColors.border),
          ),
          child: ada
              ? Row(
                  children: <Widget>[
                    const Icon(
                      Icons.check_circle_rounded,
                      size: 15,
                      color: AppColors.successText,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        file,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textStrong,
                          fontSize: 8.5,
                        ),
                      ),
                    ),
                  ],
                )
              : Text(
                  kosong,
                  style: const TextStyle(
                    color: AppColors.textSubtle,
                    fontSize: 8.5,
                  ),
                ),
        ),
      ],
    );
  }
}
