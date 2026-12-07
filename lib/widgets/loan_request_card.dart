import 'package:flutter/material.dart';

import '../models/loan_request.dart';
import '../utils/constants.dart';

/// Card pengajuan dengan status dan informasi prosesnya.
class LoanRequestCard extends StatelessWidget {
  const LoanRequestCard({
    super.key,
    required this.request,
    this.showProgress = true,
  });

  final LoanRequest request;
  final bool showProgress;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.border),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: const BoxDecoration(
                  color: AppColors.primarySoft,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.assignment_outlined,
                  size: 18,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      request.number,
                      style: const TextStyle(
                        color: AppColors.textStrong,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      request.vehicleName,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 8,
                      ),
                    ),
                  ],
                ),
              ),
              _StatusBadge(status: request.status),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          _RequestRow(label: 'Kode Kendaraan', value: request.vehicleCode),
          _RequestRow(label: 'Nomor Plat', value: request.plateNumber),
          _RequestRow(label: 'Keperluan', value: request.purpose),
          _RequestRow(label: 'Tujuan', value: request.destination),
          _RequestRow(label: 'Tanggal Pengajuan', value: request.submittedAt),
          _RequestRow(label: 'Rencana Pinjam', value: request.borrowDate),
          _RequestRow(label: 'Rencana Kembali', value: request.returnDate),
          if (request.approver != null)
            _RequestRow(label: 'Disetujui Oleh', value: request.approver!),
          if (showProgress) ...[
            const SizedBox(height: AppSpacing.xs),
            _WaitingProgress(status: request.status, catatan: request.catatan),
          ],
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final LoanRequestStatus status;

  @override
  Widget build(BuildContext context) {
    final (Color background, Color foreground) = switch (status) {
      LoanRequestStatus.menungguPersetujuan => (
        const Color(0xFFFFF4E5),
        const Color(0xFFB26A00),
      ),
      LoanRequestStatus.disetujui => (
        const Color(0xFFE7F7EE),
        const Color(0xFF1B7F45),
      ),
      LoanRequestStatus.ditolak => (const Color(0xFFFDECEC), AppColors.danger),
      // Perjalanan sudah kembali; dibedakan dari "Disetujui" supaya jelas
      // pengajuannya bukan lagi sedang berjalan.
      LoanRequestStatus.selesai => (
        const Color(0xFFE7F1FD),
        const Color(0xFF1B4F8A),
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          color: foreground,
          fontSize: 7,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _RequestRow extends StatelessWidget {
  const _RequestRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: const TextStyle(color: AppColors.textSubtle, fontSize: 8),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: AppColors.textStrong,
                fontSize: 8,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Keterangan tahap di bawah data pengajuan.
///
/// Mengikuti status yang tersimpan di `dt_peminjaman`:
/// - `P` masih menunggu keputusan atasan (indikator antrean).
/// - `D` sudah disetujui, tapi perjalanan belum dimulai — kendaraannya belum
///   bepergian sampai pengguna menekan "Mulai Perjalanan" di Antrean Saya.
/// - `S` perjalannya sudah selesai dan pindah ke Riwayat Kendaraan.
class _WaitingProgress extends StatelessWidget {
  const _WaitingProgress({required this.status, this.catatan});

  final LoanRequestStatus status;
  final String? catatan;

  bool get _menunggu => status == LoanRequestStatus.menungguPersetujuan;
  bool get _ditolak => status == LoanRequestStatus.ditolak;

  IconData get _ikon => switch (status) {
    LoanRequestStatus.menungguPersetujuan => Icons.hourglass_top_rounded,
    LoanRequestStatus.disetujui => Icons.directions_car_outlined,
    LoanRequestStatus.ditolak => Icons.cancel_outlined,
    LoanRequestStatus.selesai => Icons.check_circle_outline,
  };

  String get _keterangan {
    if (_ditolak) {
      final alasan = (catatan ?? '').trim();
      return alasan.isNotEmpty
          ? 'Pengajuan ini ditolak atasan.\nKeterangan: $alasan'
          : 'Pengajuan ini ditolak atasan.';
    }
    return switch (status) {
      LoanRequestStatus.menungguPersetujuan =>
        'Pengajuan sedang menunggu persetujuan atasan.',
      LoanRequestStatus.disetujui =>
        'Pengajuan sudah disetujui. Mulai perjalanan di Antrean Saya untuk '
            'menggunakan kendaraan.',
      LoanRequestStatus.ditolak => 'Pengajuan ini ditolak atasan.',
      LoanRequestStatus.selesai => 'Pengajuan ini sudah selesai diproses.',
    };
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: AppSpacing.md),
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: _ditolak ? const Color(0xFFFDECEC) : AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(AppRadius.medium),
        border: _ditolak ? Border.all(color: const Color(0xFFF5C6CB)) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                _ikon,
                size: 14,
                color: _ditolak ? AppColors.danger : AppColors.primary,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  _keterangan,
                  style: TextStyle(
                    color: _ditolak
                        ? const Color(0xFF842029)
                        : AppColors.textMuted,
                    fontSize: 8,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
          // Indikator antrean hanya ada selama pengajuan masih menunggu
          // keputusan atasan.
          if (_menunggu) ...[
            const SizedBox(height: AppSpacing.md),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.pill),
              child: const LinearProgressIndicator(
                value: 0.5,
                minHeight: 3,
                backgroundColor: AppColors.segmentedTrack,
                valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
