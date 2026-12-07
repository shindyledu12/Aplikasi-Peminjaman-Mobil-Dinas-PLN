import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/user_loan.dart';
import '../services/api_fueling_request_service.dart';
import '../services/trip_session_store.dart';
import '../services/whatsapp_launcher.dart';
import '../state/auth_state.dart';
import '../state/loan_state.dart';
import '../utils/app_navigation.dart';
import '../widgets/app_bottom_navigation.dart';
import '../widgets/loan_progress.dart';
import '../widgets/state_views.dart';
import 'trip_completion_page.dart';
import 'trip_detail_page.dart';
import 'user_pengisian_page.dart';

/// Halaman "Antrean Saya": status peminjaman kendaraan milik user yang
/// sedang login, diambil dari `dt_peminjaman`.
///
/// Kalau [kdPeminjaman] diisi, halaman menampilkan peminjaman itu saja.
/// Dipakai saat baris di "Aktivitas Terakhir" diketuk, supaya pengguna
/// melihat alur dari peminjaman yang dia pilih — bukan peminjaman aktif
/// yang kebetulan berbeda.
///
/// Kalau [hanyaDisetujui] true, halaman dipakai untuk kategori "Perjalanan
/// Aktif" di Beranda: peminjaman yang belum disetujui atasan (status `P`)
/// tidak ditampilkan sama sekali. Yang di dalamnya hanya peminjaman yang
/// sudah disetujui, atau placeholder empty state kalau belum ada — supaya
/// kategori yang berbeda tidak menampilkan data yang sama.
class QueuePage extends StatefulWidget {
  const QueuePage({super.key, this.kdPeminjaman, this.hanyaDisetujui = false});

  /// Nomor peminjaman tertentu; null berarti peminjaman aktif.
  final String? kdPeminjaman;

  /// True kalau halaman ini dipakai sebagai isi kategori "Perjalanan Aktif".
  final bool hanyaDisetujui;

  @override
  State<QueuePage> createState() => _QueuePageState();
}

class _QueuePageState extends State<QueuePage> {
  Timer? _statusRefreshTimer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // Halaman ini dimuat ulang setiap kali dibuka supaya status yang
    // baru berubah di server (mis. disetujui Admin) langsung terlihat.
    if (_sedangTerlihat) {
      return;
    }

    _sedangTerlihat = true;

    final LoanState loanState = LoanStateScope.of(context);
    final String kdUser = AuthStateScope.maybeOf(context)?.kdUser ?? '';
    final String? kdPeminjaman = widget.kdPeminjaman;
    // Polling juga harus memuat peminjaman spesifik. Halaman ini sering
    // dibuka dari Aktivitas Terakhir dengan kdPeminjaman, sehingga memuat
    // activeLoan saja bisa melewatkan perubahan saat Driver mulai berangkat.
    _statusRefreshTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted) return;
      if (kdPeminjaman != null && kdPeminjaman.isNotEmpty) {
        loanState.loadLoan(kdPeminjaman: kdPeminjaman);
      } else {
        loanState.loadActiveLoan(kdUser: kdUser);
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        // Catatan "Mulai Perjalanan" dipakai untuk membedakan kartu
        // "Disetujui" dari "Dalam Perjalanan".
        loanState.muatCatatan();
        if (kdPeminjaman != null && kdPeminjaman.isNotEmpty) {
          loanState.loadLoan(kdPeminjaman: kdPeminjaman);
        } else {
          loanState.loadActiveLoan(kdUser: kdUser);
        }
      }
    });
  }

  /// True setelah halaman pernah terlihat, supaya request tidak diulang
  /// setiap `didChangeDependencies` dipanggil.
  bool _sedangTerlihat = false;

  @override
  void dispose() {
    _statusRefreshTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final LoanState loanState = LoanStateScope.of(context);
    final UserLoan? loan = loanState.activeLoan;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.white,
        statusBarIconBrightness: Brightness.dark,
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
            'Antrean Saya',
            style: TextStyle(
              color: Color(0xFF20252B),
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        body: SafeArea(top: false, child: _body(loanState, loan)),
        bottomNavigationBar: const AppBottomNavigation(
          // Antrean Saya dibuka dari Beranda, jadi menu Beranda yang aktif.
          selectedTab: AppTab.beranda,
        ),
      ),
    );
  }

  Widget _body(LoanState loanState, UserLoan? loan) {
    // Kategori "Perjalanan Aktif" hanya menampilkan peminjaman yang sudah
    // disetujui atasan (status `D`) atau perjalanan yang sedang berjalan.
    // Pengajuan yang masih menunggu persetujuan milik kategori "Pengajuan
    // Aktif", jadi di sini tidak boleh ikut tampil.
    if (widget.hanyaDisetujui && !_sudahDisetujui(loanState, loan)) {
      return _Panel(
        child: EmptyStateView(
          title: 'Belum Ada Perjalanan Aktif',
          description:
              'Perjalanan akan muncul di sini setelah pengajuan peminjaman '
              'Anda disetujui atasan.',
          icon: Icons.route_outlined,
        ),
      );
    }

    if (loanState.loanError != null && loan == null) {
      return _Panel(
        child: ErrorStateView(
          message: loanState.loanError!,
          onRetry: () => loanState.loadActiveLoan(
            kdUser: AuthStateScope.maybeOf(context)?.kdUser ?? '',
          ),
        ),
      );
    }

    if (loanState.isLoadingLoan && loan == null) {
      return const _Panel(child: LoadingStateView());
    }

    if (loan == null) {
      return const _Panel(
        child: EmptyStateView(
          title: 'Tidak ada pengajuan',
          description:
              'Saat ini Anda tidak melakukan pengajuan peminjaman kendaraan.',
          icon: Icons.description_outlined,
        ),
      );
    }

    final bool dalamPerjalanan =
        loan.trip.sedangBerjalan ||
        loanState.catatanPerjalanan.sedangJalan(loan.kdPeminjaman);
    final LoanStatus progressStatus = switch (loan.status) {
      UserLoanStatus.menunggu => LoanStatus.pengajuan,
      UserLoanStatus.antrean => LoanStatus.antrean,
      UserLoanStatus.berjalan => dalamPerjalanan
          ? LoanStatus.dalamPerjalanan
          : LoanStatus.disetujui,
      UserLoanStatus.selesai => LoanStatus.selesai,
      UserLoanStatus.ditolak => LoanStatus.selesai,
    };

    return RefreshIndicator(
      color: const Color(0xFF0B75D1),
      // Tarik ke bawah untuk memuat ulang status peminjaman.
      onRefresh: () async {
        final String? kdPeminjaman = widget.kdPeminjaman;
        if (kdPeminjaman != null && kdPeminjaman.isNotEmpty) {
          await loanState.loadLoan(kdPeminjaman: kdPeminjaman);
        } else {
          await loanState.loadActiveLoan(
            kdUser: AuthStateScope.maybeOf(context)?.kdUser ?? '',
          );
        }
      },
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LoanProgress(status: progressStatus),
            const SizedBox(height: 8),
            _QueueCard(loan: loan),
          ],
        ),
      ),
    );
  }
}

/// True kalau peminjaman ini sudah layak masuk kategori "Perjalanan Aktif",
/// yaitu sudah disetujui atasan (status `D`) atau perjalanannya sudah
/// dimulai di perangkat ini.
///
/// Status `P` (menunggu persetujuan) sengaja tidak dihitung, supaya
/// pengajuan yang belum disetujui tidak pernah terlihat sebagai perjalanan
/// yang sedang berjalan.
bool _sudahDisetujui(LoanState loanState, UserLoan? loan) {
  if (loan == null) {
    return false;
  }

  if (loan.sedangBerjalan) {
    return true;
  }

  return loanState.catatanPerjalanan.sedangJalan(loan.kdPeminjaman);
}

/// Pembungkus supaya empty state tetap berada di tengah layar.
class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFDCE1E6)),
        ),
        child: child,
      ),
    );
  }
}

/// Kartu peminjaman di Antrean Saya.
///
/// Tampilannya mengikuti dua keadaan:
///
/// * **Disetujui** — Admin sudah menyetujui, perjalanan belum dimulai, jadi
///   yang tampil jadwal, tujuan, keperluan, dan tombol "Mulai Perjalanan".
/// * **Dalam Perjalanan** — user sudah menekan tombol tadi, jadi tampil
///   driver, waktu mulai, tujuan, peta rute, dan tombol "Detail Perjalanan".
class _QueueCard extends StatefulWidget {
  const _QueueCard({required this.loan});

  final UserLoan loan;

  @override
  State<_QueueCard> createState() => _QueueCardState();
}

class _QueueCardState extends State<_QueueCard> {
  UserLoan get loan => widget.loan;

  bool get _hasDriver => loan.punyaDriver;

  bool get _isFinished => loan.status == UserLoanStatus.selesai;

  /// True selama "Mulai Perjalanan" (motor) sedang dipanggil ke server,
  /// supaya tombol tidak bisa ditekan dua kali.
  bool _memulai = false;

  @override
  Widget build(BuildContext context) {
    final LoanState loanState = LoanStateScope.of(context);

    // Perjalanan dianggap sedang berjalan kalau server sudah mencatatnya
    // (`dt_perjalanan.status = BERANGKAT`) atau kalau ada catatan lokal
    // dari data yang sudah tercatat sebelum fitur Driver ada.
    final bool dalamPerjalanan =
        loan.trip.sedangBerjalan ||
        loanState.catatanPerjalanan.sedangJalan(loan.kdPeminjaman);
    final bool belumMulai = loan.sedangBerjalan && !dalamPerjalanan;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: const BorderRadius.all(Radius.circular(12)),
            border: Border.all(color: const Color(0xFFE1E5E8)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x12000000),
                blurRadius: 4,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 82,
                    height: 62,
                    child: Image.asset(
                      loan.vehicle.imageAsset,
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.high,
                      // Kalau gambar bawaan tidak terbaca, ikon ikut sesuai
                      // jenis kendaraan supaya kartu tidak kosong.
                      errorBuilder: (context, error, stackTrace) => Icon(
                        loan.vehicle.type.name == 'motor'
                            ? Icons.two_wheeler
                            : Icons.directions_car,
                        color: const Color(0xFF0B75D1),
                        size: 34,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 2),
                        Text(
                          loan.vehicle.name,
                          style: const TextStyle(
                            color: Color(0xFF20252B),
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${loan.vehicle.code}   ${loan.vehicle.plateNumber}',
                          style: const TextStyle(
                            color: Color(0xFF65707A),
                            fontSize: 8,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Key dipakai widget test supaya badge status bisa diuji
                  // tanpa tercampur dengan label langkah di progress bar.
                  _QueueStatusBadge(
                    key: const ValueKey('queue_status_badge'),
                    status: loan.status,
                    dalamPerjalanan: dalamPerjalanan,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Divider(height: 1, color: Color(0xFFE7EAED)),
              if (dalamPerjalanan)
                ..._tampilanDalamPerjalanan(loanState)
              else
                ..._tampilanDisetujui(),
            ],
          ),
        ),
        const SizedBox(height: 18),
        _tombolUtama(loanState, belumMulai, dalamPerjalanan),
      ],
    );
  }

  /// Isi kartu sebelum perjalanan dimulai, mengikuti gambar "Disetujui".
  List<Widget> _tampilanDisetujui() => [
    const SizedBox(height: 10),
    // Nomor peminjaman dari `dt_peminjaman`. Untuk pengajuan yang baru
    // dikirim, inilah penanda yang sama dengan yang dipesan dari server,
    // jadi pengguna bisa mencocokkannya dengan daftar pengajuannya.
    if (loan.kdPeminjaman.isNotEmpty) ...[
      _BarisIkon(
        icon: Icons.confirmation_number_outlined,
        teks: loan.kdPeminjaman,
      ),
      const SizedBox(height: 8),
    ],
    _TanggalBlok(
      label: 'Tanggal Pinjam',
      tanggal: loan.startDate,
      jam: loan.startTime,
    ),
    const SizedBox(height: 8),
    _TanggalBlok(
      label: 'Tanggal Kembali',
      tanggal: loan.returnDate,
      jam: loan.returnTime,
    ),
    const SizedBox(height: 8),
    _BarisIkon(icon: Icons.place_outlined, teks: loan.tujuanLabel),
    const SizedBox(height: 8),
    _BarisIkon(icon: Icons.people_outline, teks: loan.penumpangLabel),
    const SizedBox(height: 8),
    _BarisIkon(icon: Icons.assignment_outlined, teks: loan.keperluanLabel),
    if (loan.sedangBerjalan) ...[
      const SizedBox(height: 10),
      _InfoBarHijau(
        teks: _hasDriver
            ? 'Kendaraan dan Driver telah ditentukan'
            : 'Kendaraan telah ditentukan',
      ),
    ],
    // Pengajuan yang baru dikirim belum disetujui: kendaraannya belum dipakai
    // dan perjalanan belum jalan. Pemberitahuan ini yang membuat tahap
    // "Menunggu Persetujuan" terasa jelas di kartu.
    if (loan.status == UserLoanStatus.menunggu) ...[
      const SizedBox(height: 10),
      const _InfoBarTunggu(
        teks:
            'Pengajuan sudah dikirim dan sedang menunggu persetujuan atasan. '
            'Kendaraan belum digunakan.',
      ),
    ],
    if (loan.status == UserLoanStatus.ditolak) ...[
      const SizedBox(height: 10),
      _InfoBarDitolak(
        keterangan: loan.punyaCatatan
            ? loan.catatanLabel
            : 'Pengajuan peminjaman kendaraan ditolak oleh Admin.',
      ),
    ],
    // Angka jarak dan durasi muncul setelah perjalanan selesai, karena
    // keduanya dihitung dari `dt_perjalanan`.
    if (_isFinished) ...[
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: _MetricBox(label: 'Jarak', value: loan.trip.jarakLabel),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _MetricBox(
              label: 'Durasi',
              value: loan.trip.sudahKembali ? _durasiLabel(loan.trip) : '-',
            ),
          ),
        ],
      ),
    ],
    if (_hasDriver) ...[
      const SizedBox(height: 10),
      _BarisDriver(
        nama: loan.driverLabel,
        telepon: loan.driverPhone,
        denganTelepon: loan.driverPhone != null &&
            loan.driverPhone!.isNotEmpty &&
            loan.driverPhone != '-',
        onTelepon: () => _contactDriver(),
      ),
    ],
    const SizedBox(height: 4),
  ];

  /// Isi kartu selama perjalanan berlangsung, mengikuti gambar
  /// "Dalam Perjalanan".
  List<Widget> _tampilanDalamPerjalanan(LoanState loanState) {
    final CatatanPerjalanan? catatan = loanState.catatanPerjalanan.ambil(
      loan.kdPeminjaman,
    );

    return [
      const SizedBox(height: 8),
      if (_hasDriver) ...[
        _BarisDriver(
          nama: loan.driverLabel,
          telepon: loan.driverPhone,
          denganTelepon: true,
          onTelepon: () => _contactDriver(),
        ),
        const SizedBox(height: 8),
        const Divider(height: 1, color: Color(0xFFE7EAED)),
        const SizedBox(height: 8),
      ],
      _BarisBertingkat(
        icon: Icons.hourglass_top_outlined,
        label: 'Mulai Perjalanan',
        nilai: catatan?.mulaiLabel ?? loan.jadwalMulai,
      ),
      const SizedBox(height: 8),
      _BarisBertingkat(
        icon: Icons.place_outlined,
        label: 'Tujuan',
        nilai: loan.tujuanLabel,
      ),
      const SizedBox(height: 10),
      _KartuStatusPerjalananUser(
        asal: (loan.lokasiJemput?.isNotEmpty ?? false)
            ? loan.lokasiJemput!
            : 'Kantor PLN UP3 Magelang',
        tujuan: loan.tujuanLabel,
        perkiraanJarak: (loan.jarakKm != null && loan.jarakKm! > 0)
            ? '${loan.jarakKm!.toStringAsFixed(1)} km'
            : (catatan != null && catatan.estimasiJarakKm != null && catatan.estimasiJarakKm! > 0
                ? '${catatan.estimasiJarakKm!.toStringAsFixed(1)} km'
                : (loan.trip.jarakKm != null
                    ? '${loan.trip.jarakKm!.toStringAsFixed(1)} km'
                    : (loan.trip.jarakLabel != '-' ? loan.trip.jarakLabel : null))),
        namaDriver: _hasDriver ? loan.driverLabel : null,
      ),
      const SizedBox(height: 4),
    ];
  }

  /// Tombol di bawah kartu.
  ///
  /// Peminjaman berdriver tidak dimulai dari sisi User: yang mengatur
  /// adalah Admin (persetujuan) dan Driver (memulai perjalanan), jadi dua
  /// status menunggu di bawah ini sengaja ditampilkan sebagai keterangan
  /// baca-saja yang tidak bisa ditekan. Hanya "Detail Perjalanan" yang
  /// tetap bisa ditekan, karena isinya murni informasi perjalanan.
  ///
  /// Peminjaman tanpa driver (motor) dijalankan User sendiri, jadi kartu
  /// menampilkan tombol "Mulai Perjalanan" sebelum jalan, dan tombol
  /// "Selesai Perjalanan" saat sedang dalam perjalanan.
  Widget _tombolUtama(
    LoanState loanState,
    bool belumMulai, [
    bool dalamPerjalanan = false,
  ]) {
    if (loan.status == UserLoanStatus.ditolak) {
      return const _StatusDitolak(teks: 'Pengajuan Ditolak');
    }

    if (loan.dijalankanUserSendiri && belumMulai) {
      return _tombolMulaiMotor();
    }

    if (loan.dijalankanUserSendiri && dalamPerjalanan) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _TombolBiru(
            teks: 'Selesai Perjalanan',
            onPressed: () async {
              final bool? selesai = await Navigator.of(context).push<bool>(
                MaterialPageRoute<bool>(
                  builder: (_) => TripCompletionPage(loan: loan),
                ),
              );
              if (selesai == true && mounted) {
                final String kdUser =
                    AuthStateScope.maybeOf(context)?.kdUser ?? '';
                if (kdUser.isNotEmpty) {
                  await loanState.loadActiveLoan(kdUser: kdUser);
                }
                if (loan.kdPeminjaman.isNotEmpty) {
                  await loanState.loadLoan(kdPeminjaman: loan.kdPeminjaman);
                }
              }
            },
          ),
          const SizedBox(height: 8),
          _TombolGaris(
            teks: 'Detail Perjalanan',
            onPressed: _bukaDetailPerjalanan,
          ),
        ],
      );
    }

    final String teks;
    if (loanState.status == LoanStatus.pengajuan) {
      teks = 'Menunggu Persetujuan Admin';
    } else if (belumMulai) {
      teks = 'Menunggu Driver Memulai';
    } else {
      teks = 'Detail Perjalanan';
    }

    // Status menunggu tidak bisa ditekan: Admin yang menyetujui pengajuan
    // dan Driver yang memulai perjalanan.
    if (teks != 'Detail Perjalanan') {
      return _StatusMenunggu(teks: teks);
    }

    return _TombolBiru(
      teks: teks,
      onPressed: _bukaDetailPerjalanan,
    );
  }

  Future<void> _bukaDetailPerjalanan() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TripDetailPage(kdPeminjaman: loan.kdPeminjaman),
      ),
    );
    if (!mounted) {
      return;
    }
    final String kdUser = AuthStateScope.maybeOf(context)?.kdUser ?? '';
    final LoanState? loanState = LoanStateScope.maybeOf(context);
    if (kdUser.isNotEmpty) {
      await loanState?.loadActiveLoan(kdUser: kdUser);
    }
    if (loan.kdPeminjaman.isNotEmpty) {
      await loanState?.loadLoan(kdPeminjaman: loan.kdPeminjaman);
    }
  }

  /// Tombol untuk peminjaman motor sebelum perjalanan dimulai.
  ///
  /// Pengisian BBM/listrik bersifat opsional: user boleh mengajukan lebih
  /// dulu lalu menunggu persetujuan Admin, atau langsung berangkat tanpa
  /// pengisian (skip). Selama pengajuan masih menunggu Admin, "Mulai
  /// Perjalanan" ditahan sebagai keterangan baca-saja.
  ///
  /// Aksi "Ajukan Pengisian" disembunyikan kalau pengisian sudah
  /// disetujui (tidak ada lagi yang perlu diajukan) atau masih menunggu
  /// (sudah terkirim, belum boleh diajukan lagi).
  Widget _tombolMulaiMotor() {
    final bool ditahan = loan.pengisianMenunggu;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (ditahan)
          _StatusMenunggu(
            teks: loan.alasanMulaiDitahan ?? 'Menunggu persetujuan Admin.',
          )
        else
          _TombolBiru(
            teks: 'Mulai Perjalanan',
            onPressed: _memulai ? null : _mulaiPerjalanan,
          ),
        if (!loan.pengisianDisetujui && !loan.pengisianMenunggu) ...[
          const SizedBox(height: 8),
          _TombolPengisian(onPressed: _bukaPengisian),
        ],
      ],
    );
  }

  /// Memulai perjalanan motor lewat backend (`alur_driver.php` aksi `mulai`).
  ///
  /// Peminjaman tanpa driver divalidasi server lewat `kd_user`, bukan
  /// `kd_driver`, jadi field driver sengaja dikosongkan. Setelah berhasil,
  /// peminjaman dimuat ulang supaya kartu langsung menampilkan tahap
  /// "Dalam Perjalanan".
  Future<void> _mulaiPerjalanan() async {
    if (_memulai) {
      return;
    }

    setState(() => _memulai = true);

    final LoanState loanState = LoanStateScope.of(context);
    final String authKdUser = AuthStateScope.maybeOf(context)?.kdUser ?? '';
    final String kdUser =
        authKdUser.isNotEmpty ? authKdUser : (loan.kdUser ?? '');

    // 1. Simpan catatan lokal dan perbarui status ke dalamPerjalanan
    //    agar langkah "Dalam Perjalanan" di progress bar (LoanProgress)
    //    dan kartu antrean langsung beralih seketika.
    await loanState.mulaiPerjalanan(loan);

    // 2. Hubungi endpoint alur_driver.php aksi mulai di backend.
    final DataResult<String?> hasil = await ApiFuelingRequestService.create()
        .startTrip(
          kdPeminjaman: loan.kdPeminjaman,
          kdDriver: '',
          kdUser: kdUser,
        );

    if (!mounted) {
      return;
    }

    if (hasil.isError) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(hasil.errorMessage ?? 'Perjalanan gagal dimulai di server.'),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Perjalanan dimulai.')),
      );
    }

    // 3. Muat ulang status dari server agar sinkron dengan database
    if (kdUser.isNotEmpty) {
      await loanState.loadActiveLoan(kdUser: kdUser);
    }
    if (loan.kdPeminjaman.isNotEmpty) {
      await loanState.loadLoan(kdPeminjaman: loan.kdPeminjaman);
    }

    if (mounted) {
      setState(() => _memulai = false);
    }
  }

  /// Membuka form pengajuan pengisian untuk peminjaman motor.
  ///
  /// Peminjaman mobil tidak membuka form ini karena pengisian BBM/listrik mobil
  /// merupakan tanggung jawab driver.
  /// Setelah form ditutup dengan hasil `true`, peminjaman dimuat ulang
  /// supaya status pengisian terbaru (mis. "menunggu") langsung terbaca dan
  /// tombol "Mulai Perjalanan" ikut menyesuaikan.
  Future<void> _bukaPengisian() async {
    if (loan.isMobil) {
      return;
    }

    final bool? sukses = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => UserPengisianPage(loan: loan)),
    );

    if (sukses != true || !mounted) {
      return;
    }

    await LoanStateScope.of(context).loadActiveLoan(
      kdUser: AuthStateScope.maybeOf(context)?.kdUser ?? '',
    );
  }

  /// Durasi perjalanan dari tanggal/jam berangkat sampai kembali.
  ///
  /// Dihitung ulang di aplikasi karena server hanya mengirim teks
  /// tanggal dan jam terpisah.
  static String _durasiLabel(UserTrip trip) {
    final DateTime? mulai = _waktu(trip.tanggalBerangkat, trip.jamBerangkat);
    final DateTime? selesai = _waktu(trip.tanggalKembali, trip.jamKembali);

    if (mulai == null || selesai == null || !selesai.isAfter(mulai)) {
      return '-';
    }

    final int menit = selesai.difference(mulai).inMinutes;

    return menit >= 60
        ? '${menit ~/ 60} jam ${menit % 60} menit'
        : '$menit menit';
  }

  /// Mengubah "21 Sep 2026" + "16:00" menjadi [DateTime].
  static DateTime? _waktu(String tanggal, String jam) {
    const List<String> bulan = [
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

    if (tanggal.trim() == '-' || jam.trim() == '-') {
      return null;
    }

    final List<String> bagian = tanggal.trim().split(RegExp(r'\s+'));
    if (bagian.length != 3) {
      return null;
    }

    final int? hari = int.tryParse(bagian[0]);
    final int indexBulan = bulan.indexWhere(
      (nama) => nama.toLowerCase() == bagian[1].toLowerCase(),
    );
    final int? tahun = int.tryParse(bagian[2]);

    if (hari == null || indexBulan == -1 || tahun == null) {
      return null;
    }

    final List<String> waktu = jam.trim().split(RegExp(r'[:.]'));
    final int? jamAngka = waktu.isNotEmpty ? int.tryParse(waktu[0]) : null;
    final int menitAngka = waktu.length > 1 ? (int.tryParse(waktu[1]) ?? 0) : 0;

    return DateTime(tahun, indexBulan + 1, hari, jamAngka ?? 0, menitAngka);
  }

  Future<void> _contactDriver() async {
    final opened = await openDriverWhatsApp(loan.driverPhone ?? '');
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('WhatsApp tidak tersedia pada perangkat ini.'),
        ),
      );
    }
  }
}

class _QueueStatusBadge extends StatelessWidget {
  const _QueueStatusBadge({
    super.key,
    required this.status,
    this.dalamPerjalanan = false,
  });

  final UserLoanStatus status;

  /// True kalau user sudah menekan "Mulai Perjalanan".
  ///
  /// Peminjaman berstatus `D` di database dipakai untuk dua tahap, jadi
  /// badge-nya yang membedakan "Disetujui" dan "Dalam Perjalanan".
  final bool dalamPerjalanan;

  @override
  Widget build(BuildContext context) {
    final (background, foreground, label, icon) = switch (status) {
      UserLoanStatus.menunggu => (
        const Color(0xFF0B75D1),
        Colors.white,
        'Menunggu persetujuan',
        Icons.schedule,
      ),
      UserLoanStatus.antrean => (
        const Color(0xFFFFE7A8),
        const Color(0xFF9A6A00),
        'Antrean',
        Icons.hourglass_empty,
      ),
      UserLoanStatus.berjalan when dalamPerjalanan => (
        const Color(0xFF0B75D1),
        Colors.white,
        'Dalam Perjalanan',
        Icons.directions_car,
      ),
      UserLoanStatus.berjalan => (
        const Color(0xFFC8F0CE),
        const Color(0xFF1E9B3B),
        'Disetujui',
        Icons.check_circle,
      ),
      UserLoanStatus.selesai => (
        const Color(0xFFC8F0CE),
        const Color(0xFF1E9B3B),
        'Selesai',
        Icons.check_circle,
      ),
      UserLoanStatus.ditolak => (
        const Color(0xFFF8D7DA),
        const Color(0xFFB02A37),
        'Ditolak',
        Icons.cancel,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 9, color: foreground),
          const SizedBox(width: 3),
          Text(
            label,
            style: TextStyle(
              color: foreground,
              fontSize: 7,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Baris tanggal dengan label di atasnya, lalu tanggal dan jam berdampingan.
class _TanggalBlok extends StatelessWidget {
  const _TanggalBlok({
    required this.label,
    required this.tanggal,
    required this.jam,
  });

  final String label;
  final String tanggal;
  final String jam;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(color: Color(0xFF65707A), fontSize: 8),
        ),
        const SizedBox(height: 5),
        Wrap(
          spacing: 14,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _NilaiDenganIkon(
              icon: Icons.calendar_today_outlined,
              teks: tanggal,
            ),
            _NilaiDenganIkon(icon: Icons.access_time_outlined, teks: jam),
          ],
        ),
      ],
    );
  }
}

class _NilaiDenganIkon extends StatelessWidget {
  const _NilaiDenganIkon({required this.icon, required this.teks});

  final IconData icon;
  final String teks;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: const Color(0xFF65707A)),
        const SizedBox(width: 5),
        Text(
          teks,
          style: const TextStyle(
            color: Color(0xFF2E3742),
            fontSize: 8.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// Baris ikon + teks, dipakai tujuan, jumlah penumpang, dan keperluan.
class _BarisIkon extends StatelessWidget {
  const _BarisIkon({required this.icon, required this.teks});

  final IconData icon;
  final String teks;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 15, color: const Color(0xFF0B75D1)),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            teks,
            style: const TextStyle(
              color: Color(0xFF2E3742),
              fontSize: 8.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}

/// Baris dengan ikon di kiri dan dua baris teks: label lalu nilai.
class _BarisBertingkat extends StatelessWidget {
  const _BarisBertingkat({
    required this.icon,
    required this.label,
    required this.nilai,
  });

  final IconData icon;
  final String label;
  final String nilai;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: const Color(0xFF0B75D1)),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(color: Color(0xFF77818B), fontSize: 8),
              ),
              const SizedBox(height: 2),
              Text(
                nilai,
                style: const TextStyle(
                  color: Color(0xFF20252B),
                  fontSize: 9,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BarisDriver extends StatelessWidget {
  const _BarisDriver({
    required this.nama,
    this.telepon,
    this.denganTelepon = false,
    this.onTelepon,
  });

  final String nama;
  final String? telepon;
  final bool denganTelepon;
  final VoidCallback? onTelepon;

  @override
  Widget build(BuildContext context) {
    final bool adaTelepon = telepon != null &&
        telepon!.trim().isNotEmpty &&
        telepon!.trim() != '-';

    return Row(
      children: [
        const Icon(Icons.badge_outlined, size: 17, color: Color(0xFF0B75D1)),
        const SizedBox(width: 7),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Driver',
                style: TextStyle(color: Color(0xFF65707A), fontSize: 8),
              ),
              const SizedBox(height: 2),
              Text(
                nama,
                style: const TextStyle(
                  color: Color(0xFF20252B),
                  fontSize: 9,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (adaTelepon) ...[
                const SizedBox(height: 2),
                InkWell(
                  onTap: onTelepon,
                  borderRadius: BorderRadius.circular(4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.phone_outlined,
                        size: 10,
                        color: Color(0xFF65707A),
                      ),
                      const SizedBox(width: 3),
                      Text(
                        telepon!.trim(),
                        style: const TextStyle(
                          color: Color(0xFF65707A),
                          fontSize: 8.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        if (denganTelepon)
          IconButton(
            onPressed: onTelepon,
            icon: const Icon(
              Icons.phone_in_talk_outlined,
              size: 19,
              color: Color(0xFF0B75D1),
            ),
            tooltip: 'Hubungi driver',
          ),
      ],
    );
  }
}

/// Baris informasi hijau: penanda bahwa Admin sudah menetapkan kendaraan
/// dan driver untuk peminjaman ini.
class _InfoBarHijau extends StatelessWidget {
  const _InfoBarHijau({required this.teks});

  final String teks;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFE7F7EC),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFFCDEFD6)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.verified_outlined,
            size: 14,
            color: Color(0xFF1E9B3B),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              teks,
              style: const TextStyle(
                color: Color(0xFF1E9B3B),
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

/// Pemberitahuan merah saat peminjaman ditolak, menampilkan alasan dari Admin.
class _InfoBarDitolak extends StatelessWidget {
  const _InfoBarDitolak({required this.keterangan});

  final String keterangan;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: const Color(0xFFFDECEC),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFFF5C6CB)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.cancel_outlined,
            size: 15,
            color: Color(0xFFB02A37),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Keterangan Penolakan',
                  style: TextStyle(
                    color: Color(0xFFB02A37),
                    fontSize: 8.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  keterangan,
                  style: const TextStyle(
                    color: Color(0xFF842029),
                    fontSize: 8,
                    fontWeight: FontWeight.w500,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Keterangan status ditolak yang tidak bisa ditekan di bagian bawah Antrean Saya.
class _StatusDitolak extends StatelessWidget {
  const _StatusDitolak({required this.teks});

  final String teks;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 42,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFFFDECEC),
        borderRadius: BorderRadius.circular(21),
        border: Border.all(color: const Color(0xFFF5C6CB)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.cancel_outlined,
            size: 15,
            color: Color(0xFFB02A37),
          ),
          const SizedBox(width: 7),
          Text(
            teks,
            style: const TextStyle(
              color: Color(0xFFB02A37),
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Pemberitahuan untuk tahap "Menunggu Persetujuan".
///
/// Warnanya sama dengan warna status Menunggu di badge
/// `_QueueStatusBadge`, jadi tahap menunggu selalu dikenali dengan warna
/// yang sama.
class _InfoBarTunggu extends StatelessWidget {
  const _InfoBarTunggu({required this.teks});

  final String teks;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF3FF),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFFCFE2FF)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.hourglass_top_rounded,
            size: 14,
            color: Color(0xFF0B75D1),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              teks,
              style: const TextStyle(
                color: Color(0xFF0B75D1),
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


/// Tombol biru bulat di bawah kartu.
///
/// Tombol "Mulai Perjalanan" tidak lagi ada di sisi User: perjalanan dimulai
/// oleh Driver, sehingga halaman ini hanya membuka detail perjalanan.
/// Keterangan status menunggu yang tidak bisa ditekan.
///
/// Dipakai untuk "Menunggu Persetujuan Admin" dan "Menunggu Driver
/// Memulai". Penjemputan dan persetujuan perjalanan dikendalikan Admin dan
/// Driver, jadi User hanya melihat keadaannya.
class _StatusMenunggu extends StatelessWidget {
  const _StatusMenunggu({required this.teks});

  final String teks;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 42,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFFF1F4F7),
        borderRadius: BorderRadius.circular(21),
        border: Border.all(color: const Color(0xFFDDE2E7)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.hourglass_top_rounded,
            size: 15,
            color: Color(0xFF77818B),
          ),
          const SizedBox(width: 7),
          Text(
            teks,
            style: const TextStyle(
              color: Color(0xFF5C6670),
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _TombolBiru extends StatelessWidget {
  const _TombolBiru({required this.teks, required this.onPressed});
  final String teks;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 42,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF0B75D1),
          foregroundColor: Colors.white,
          disabledBackgroundColor: const Color(0xFF7FB6E6),
          elevation: 0,
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(21),
          ),
          textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
        ),
        child: Text(teks),
      ),
    );
  }
}

class _TombolGaris extends StatelessWidget {
  const _TombolGaris({required this.teks, required this.onPressed});
  final String teks;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 42,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: const Color(0xFF0B75D1),
          side: const BorderSide(color: Color(0xFF0B75D1)),
          elevation: 0,
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(21),
          ),
          textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
        ),
        child: Text(teks),
      ),
    );
  }
}

/// Tombol garis luar untuk membuka form pengajuan pengisian (motor).
///
/// Pengisian bersifat opsional: user boleh menekan tombol ini untuk
/// mengajukan BBM atau daya ke Admin lebih dulu, atau mengabaikannya dan
/// langsung menekan "Mulai Perjalanan".
class _TombolPengisian extends StatelessWidget {
  const _TombolPengisian({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 42,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: const Icon(Icons.local_gas_station_outlined, size: 15),
        label: const Text('Ajukan Pengisian BBM/Listrik'),
        style: OutlinedButton.styleFrom(
          foregroundColor: const Color(0xFF0B75D1),
          side: const BorderSide(color: Color(0xFF0B75D1)),
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(21),
          ),
          textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

class _MetricBox extends StatelessWidget {
  const _MetricBox({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: const Color(0xFFE1E5E8)),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: const TextStyle(color: Color(0xFF77818B), fontSize: 8),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFF20252B),
              fontSize: 9,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Tampilan visual rute dan status perjalanan pada kartu Antrean Saya tanpa peta.
class _KartuStatusPerjalananUser extends StatelessWidget {
  const _KartuStatusPerjalananUser({
    required this.asal,
    required this.tujuan,
    this.perkiraanJarak,
    this.namaDriver,
  });

  final String asal;
  final String tujuan;
  final String? perkiraanJarak;
  final String? namaDriver;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFDCFCE7),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.directions_car_rounded,
                      size: 12,
                      color: Color(0xFF15803D),
                    ),
                    SizedBox(width: 4),
                    Text(
                      'Perjalanan Sedang Berlangsung',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF15803D),
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              if (perkiraanJarak != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.straighten_rounded,
                        size: 11,
                        color: Color(0xFF1D4ED8),
                      ),
                      const SizedBox(width: 3),
                      Text(
                        '± $perkiraanJarak',
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF1D4ED8),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                children: [
                  const Icon(
                    Icons.radio_button_checked_rounded,
                    size: 13,
                    color: Color(0xFF0B75D1),
                  ),
                  Container(
                    width: 2,
                    height: 20,
                    color: const Color(0xFFCBD5E1),
                  ),
                  const Icon(
                    Icons.location_on_rounded,
                    size: 13,
                    color: Color(0xFFEF4444),
                  ),
                ],
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      asal,
                      style: const TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF334155),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      tujuan,
                      style: const TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0F172A),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (namaDriver != null && namaDriver!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Pengemudi: $namaDriver siap mengantarkan hingga ke tempat tujuan.',
              style: const TextStyle(
                fontSize: 8.5,
                color: Color(0xFF64748B),
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
