import 'package:flutter/material.dart';

import '../models/history_models.dart';
import '../utils/api_config.dart';
import '../utils/constants.dart';

/// Card riwayat energi. Komponen dan layout sama untuk BBM maupun listrik;
/// hanya label, satuan, dan baris informasi yang menyesuaikan.
class EnergyHistoryCard extends StatelessWidget {
  const EnergyHistoryCard({super.key, required this.record});

  final EnergyHistory record;

  /// Teks baris "Kendaraan": nama kendaraan dan nomor plat, atau hanya
  /// nama/kode kendaraan bila platnya tidak tersedia di database.
  String get _kendaraanTeks {
    final kendaraan = record.vehicle.trim();
    final plat = record.plate.trim();

    if (kendaraan.isEmpty || kendaraan == '-') {
      return '-';
    }
    if (plat.isEmpty || plat == '-') {
      return kendaraan;
    }
    return '$kendaraan ($plat)';
  }

  @override
  Widget build(BuildContext context) {
    final isElectric = record.type == HistoryEnergyType.listrik;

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
          Text(
            isElectric ? 'Informasi Pengisian Listrik' : 'Informasi Pengisian',
            style: const TextStyle(
              color: AppColors.textStrong,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          EnergyRow(
            icon: Icons.calendar_today_outlined,
            label: isElectric ? 'Tanggal Pengisian' : 'Tanggal',
            value: record.date,
          ),
          EnergyRow(
            icon: Icons.local_gas_station_outlined,
            label: isElectric ? 'Golongan Tarif' : 'Jenis BBM',
            value: record.name,
          ),
          EnergyRow(
            icon: Icons.bolt_outlined,
            label: isElectric ? 'Jumlah Energi' : 'Jumlah Liter',
            value: '${record.amount} ${record.unit}',
          ),
          EnergyRow(
            icon: Icons.payments_outlined,
            label: isElectric ? 'Biaya Pengisian' : 'Harga per Liter',
            value: record.pricePerUnit,
          ),
          EnergyRow(
            icon: Icons.receipt_long_outlined,
            label: 'Total Biaya',
            value: record.totalCost,
          ),
          EnergyRow(
            icon: Icons.route_outlined,
            label: 'Jarak / KM',
            value: record.distanceKm,
          ),
          EnergyRow(
            icon: Icons.directions_car_outlined,
            label: 'Kendaraan',
            value: _kendaraanTeks,
          ),
          EnergyRow(
            icon: Icons.place_outlined,
            label: 'Lokasi Pengisian',
            value: record.location,
          ),
          const SizedBox(height: AppSpacing.sm),
          _BuktiPengisian(foto: record.foto),
        ],
      ),
    );
  }
}

class EnergyRow extends StatelessWidget {
  const EnergyRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Row(
        children: [
          Icon(icon, size: 15, color: AppColors.primary),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: AppColors.textSubtle, fontSize: 8),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: AppColors.primary,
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

/// Baris bukti pengisian di dalam satu kartu riwayat.
///
/// Menampilkan tombol pembuka foto bukti unggahan, atau keterangan bila
/// pengisian tersebut memang tersimpan tanpa foto.
class _BuktiPengisian extends StatelessWidget {
  const _BuktiPengisian({required this.foto});

  /// URL foto bukti dari server; kosong berarti tidak ada bukti foto.
  final String foto;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(
          Icons.receipt_long_outlined,
          size: 15,
          color: AppColors.primary,
        ),
        const SizedBox(width: AppSpacing.md),
        const Expanded(
          child: Text(
            'Bukti Pengisian',
            style: TextStyle(color: AppColors.textSubtle, fontSize: 8),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        if (foto.isEmpty)
          const Text(
            'Belum ada foto',
            textAlign: TextAlign.right,
            style: TextStyle(color: AppColors.textSubtle, fontSize: 8),
          )
        else
          OutlinedButton(
            onPressed: () => _tampilkanFoto(context),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primary,
              side: const BorderSide(color: AppColors.primary),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.small),
              ),
            ),
            child: const Text('Lihat foto', style: TextStyle(fontSize: 8)),
          ),
      ],
    );
  }

  /// Membuka foto bukti pada dialog layar penuh yang bisa diperbesar.
  Future<void> _tampilkanFoto(BuildContext context) {
    final String urlFoto = ApiConfig.urlFotoUpload(foto);
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (context) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(AppSpacing.xl),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.9,
            maxHeight: MediaQuery.sizeOf(context).height * 0.7,
          ),
          child: Stack(
            children: [
              Center(
                child: InteractiveViewer(
                  child: Image.network(
                    urlFoto.isNotEmpty ? urlFoto : foto,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) => const Text(
                      'Foto bukti tidak bisa dimuat.',
                      style: TextStyle(color: Colors.white, fontSize: 11),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: AppSpacing.xs,
                right: AppSpacing.xs,
                child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white),
                  tooltip: 'Tutup',
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Card bukti pengisian.
class FuelProofCard extends StatelessWidget {
  const FuelProofCard({super.key, this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          const Icon(Icons.receipt_long_outlined, color: AppColors.textStrong),
          const SizedBox(width: AppSpacing.lg),
          const Expanded(
            child: Text(
              'Bukti Pengisian',
              style: TextStyle(
                color: AppColors.textStrong,
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          OutlinedButton(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primary,
              side: const BorderSide(color: AppColors.primary),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.small),
              ),
            ),
            child: const Text('Lihat foto', style: TextStyle(fontSize: 8)),
          ),
        ],
      ),
    );
  }
}
