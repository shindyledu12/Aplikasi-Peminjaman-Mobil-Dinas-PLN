import 'package:flutter/material.dart';

import '../../utils/constants.dart';
import '../../widgets/driver_ui.dart';

/// Halaman informasi sederhana untuk menu Pengaturan, Bantuan, dan Tentang
/// Aplikasi.
///
/// Ketiganya memakai komponen yang sama: judul di app bar, kartu isi, dan
/// daftar poin. Bedanya hanya isi teksnya.
class DriverInfoPage extends StatelessWidget {
  const DriverInfoPage({
    super.key,
    required this.judul,
    required this.deskripsi,
    required this.poin,
  });

  /// Judul di app bar.
  final String judul;

  /// Penjelasan singkat di bawah judul.
  final String deskripsi;

  /// Daftar poin yang ditampilkan sebagai kartu-kartu terpisah.
  final List<DriverInfoPoint> poin;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: DriverAppBar(judul: judul),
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
              anak: Text(
                deskripsi,
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 9,
                  height: 1.5,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            for (final DriverInfoPoint point in poin) ...<Widget>[
              DriverCard(
                anak: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Container(
                      width: 24,
                      height: 24,
                      decoration: const BoxDecoration(
                        color: AppColors.primarySoft,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        point.ikon,
                        size: 13,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            point.judul,
                            style: const TextStyle(
                              color: AppColors.textStrong,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            point.keterangan,
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 8.5,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
          ],
        ),
      ),
    );
  }
}

/// Satu poin informasi: judul, keterangan, dan ikon.
class DriverInfoPoint {
  const DriverInfoPoint({
    required this.judul,
    required this.keterangan,
    required this.ikon,
  });

  final String judul;
  final String keterangan;
  final IconData ikon;
}

/// Halaman Pengaturan.
class DriverSettingsPage extends StatelessWidget {
  const DriverSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const DriverInfoPage(
      judul: 'Pengaturan',
      deskripsi:
          'Driver hanya perlu memulai perjalanan setelah pengajuan '
          'pengisiannya disetujui Admin. Semua progres perjalanan tersimpan '
          'di server, jadi berganti perangkat tidak menghilangkan riwayat.',
      poin: <DriverInfoPoint>[
        DriverInfoPoint(
          judul: 'Data Driver',
          keterangan:
              'Nama dan nomor telepon Driver mengikuti master data driver '
              'di sistem. Hubungi Admin bila perlu diperbarui.',
          ikon: Icons.badge_outlined,
        ),
        DriverInfoPoint(
          judul: 'Status Penugasan',
          keterangan:
              'Admin menugaskan kendaraan, Driver menerimanya, lalu Driver '
              'mengajukan pengisian dan menutup perjalanan.',
          ikon: Icons.assignment_turned_in_outlined,
        ),
      ],
    );
  }
}

/// Halaman Bantuan.
class DriverBantuanPage extends StatelessWidget {
  const DriverBantuanPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const DriverInfoPage(
      judul: 'Bantuan',
      deskripsi:
          'Berikut langkah yang perlu dilakukan Driver untuk menyelesaikan '
          'satu penugasan.',
      poin: <DriverInfoPoint>[
        DriverInfoPoint(
          judul: '1. Terima Penugasan',
          keterangan:
              'Buka tab Tasks Aktif di Beranda, lalu tekan Terima Pengajuan '
              'pada penugasan yang tersedia.',
          ikon: Icons.inbox_rounded,
        ),
        DriverInfoPoint(
          judul: '2. Ajukan Pengisian',
          keterangan:
              'Isi jenis energi, jumlah liter atau kWh, dan foto indikator '
              'kendaraan, lalu kirim ke Admin.',
          ikon: Icons.local_gas_station_rounded,
        ),
        DriverInfoPoint(
          judul: '3. Mulai Perjalanan',
          keterangan:
              'Tunggu persetujuan Admin. Setelah disetujui, tekan Mulai '
              'Perjalanan.',
          ikon: Icons.play_arrow_rounded,
        ),
        DriverInfoPoint(
          judul: '4. Selesaikan Perjalanan',
          keterangan:
              'Periksa ringkasan perjalanan; odometer dan jarak tempuh terisi '
              'otomatis. Lampirkan bukti struk bila perlu, lalu tekan '
              'Selesaikan Perjalanan.',
          ikon: Icons.flag_rounded,
        ),
      ],
    );
  }
}

/// Halaman Tentang Aplikasi.
class DriverTentangPage extends StatelessWidget {
  const DriverTentangPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const DriverInfoPage(
      judul: 'Tentang Aplikasi',
      deskripsi:
          'Aplikasi Driver PLN UP3 Magelang untuk menangani penugasan '
          'kendaraan dan pengajuan pengisian BBM atau daya listrik.',
      poin: <DriverInfoPoint>[
        DriverInfoPoint(
          judul: 'Driver PLN UP3 Magelang',
          keterangan: 'Versi 1.0.0 - Aplikasi Driver',
          ikon: Icons.info_outline_rounded,
        ),
        DriverInfoPoint(
          judul: 'Data tersimpan di Server',
          keterangan:
              'Penugasan, pengajuan pengisian, foto, dan data perjalanan '
              'disimpan di server sehingga dapat dipantau Admin dan peminjam.',
          ikon: Icons.cloud_done_outlined,
        ),
      ],
    );
  }
}
