import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/user_loan.dart';
import '../services/api_fueling_request_service.dart';
import '../state/auth_state.dart';
import '../state/loan_state.dart';

/// Halaman "Penyelesaian Perjalanan" pada role User.
///
/// Jarak perjalanan tertulis langsung sesuai perkiraan jarak di halaman detail,
/// tanpa perlu input manual KM Awal dan KM Akhir.
class TripCompletionPage extends StatefulWidget {
  const TripCompletionPage({super.key, this.loan, this.vehicle});

  /// Data peminjaman yang sedang ditutup.
  final UserLoan? loan;

  /// Kendaraan cadangan kalau [loan] tidak ada; dipakai widget test.
  final dynamic vehicle;

  @override
  State<TripCompletionPage> createState() => _TripCompletionPageState();
}

class _TripCompletionPageState extends State<TripCompletionPage> {
  static const Color _primaryBlue = Color(0xFF0B75D1);

  final _formKey = GlobalKey<FormState>();

  /// True setelah upaya menyiapkan catatan perjalanan lokal dijalankan.
  bool _sudahSiapkan = false;

  /// True selama perjalanan sedang ditutup ke server.
  bool _mengirim = false;

  /// True kalau perjalanan ini dijalankan user sendiri (motor tanpa driver).
  bool get _tanpaDriver =>
      widget.loan == null || !widget.loan!.isMobil;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (_sudahSiapkan) {
      return;
    }

    _sudahSiapkan = true;

    final UserLoan? loan = widget.loan;
    final LoanState? loanState = LoanStateScope.maybeOf(context);

    if (loan == null || loanState == null) {
      return;
    }

    // Dijalankan setelah frame pertama selesai
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      loanState.siapkanCatatan(loan);
    });
  }

  /// Menghitung jarak tampilan yang sama persis dengan halaman detail perjalanan.
  String _hitungJarakText(LoanState? loanState) {
    final UserLoan? loan = widget.loan;
    if (loan == null) {
      return '-';
    }

    // 1. Odometer nyata setelah perjalanan selesai
    if (loan.trip.jarakKm != null) {
      final double nilai = loan.trip.jarakKm!;
      final String angka = nilai == nilai.roundToDouble()
          ? '${nilai.round()}'
          : nilai.toStringAsFixed(1);
      return '$angka Km';
    }

    if (loan.trip.jarakLabel != '-') {
      return loan.trip.jarakLabel;
    }

    // 2. Perkiraan jarak rute dari jemput & tujuan yang ditentukan saat pengajuan
    if (loan.jarakKm != null && loan.jarakKm! > 0) {
      final double nilai = loan.jarakKm!;
      final String angka = nilai == nilai.roundToDouble()
          ? '${nilai.round()}'
          : nilai.toStringAsFixed(1);
      return '$angka Km';
    }

    // 3. Catatan perjalanan lokal
    final catatan = loanState?.catatanPerjalanan.ambil(loan.kdPeminjaman);
    if (catatan != null) {
      final double nilai = catatan.jarak();
      if (nilai > 0) {
        final String angka = nilai == nilai.roundToDouble()
            ? '${nilai.round()}'
            : nilai.toStringAsFixed(1);
        return '$angka Km';
      }
    }

    return '-';
  }

  /// Menghitung jarak numerik (km) untuk pengiriman data penutupan perjalanan.
  double _hitungJarakKm(LoanState? loanState) {
    final UserLoan? loan = widget.loan;
    if (loan == null) {
      return 0.0;
    }

    if (loan.trip.jarakKm != null && loan.trip.jarakKm! > 0) {
      return loan.trip.jarakKm!;
    }

    if (loan.jarakKm != null && loan.jarakKm! > 0) {
      return loan.jarakKm!;
    }

    final catatan = loanState?.catatanPerjalanan.ambil(loan.kdPeminjaman);
    if (catatan != null) {
      final double nilai = catatan.jarak();
      if (nilai > 0) {
        return nilai;
      }
    }

    return 0.0;
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final UserLoan? loan = widget.loan;

    // Peminjaman mobil tidak ditutup di sini. Pengisian energi dan
    // penyelesaian perjalanan untuk mobil dilakukan oleh Driver.
    if (loan != null && loan.isMobil) {
      _notify(
        'Penyelesaian perjalanan dan pengajuan pengisian dilakukan oleh '
        'Driver. Status berubah otomatis setelah Driver menyelesaikannya.',
      );

      if (!mounted) {
        return;
      }

      Navigator.of(context).pop();
      return;
    }

    if (_mengirim || loan == null) {
      return;
    }

    setState(() => _mengirim = true);

    final LoanState? loanState = LoanStateScope.maybeOf(context);
    final String authKdUser = AuthStateScope.maybeOf(context)?.kdUser ?? '';
    final String kdUser =
        authKdUser.isNotEmpty ? authKdUser : (loan.kdUser ?? '');

    // Hitung jarak sesuai perkiraan jarak di halaman detail perjalanan
    final double jarak = _hitungJarakKm(loanState);
    final catatan = loanState?.catatanPerjalanan.ambil(loan.kdPeminjaman);
    final double kmAwal = catatan?.kmAwal ?? (loan.trip.kmAwal ?? 0.0);
    final double kmAkhir = kmAwal + jarak;

    // Untuk peminjaman motor, tidak perlu mengunggah struk saat
    // menyelesaikan perjalanan.
    final DateTime now = DateTime.now();

    final DataResult<String?> hasil = await ApiFuelingRequestService.create()
        .completeTrip(
          kdPeminjaman: loan.kdPeminjaman,
          kdDriver: loan.kdDriver ?? '',
          kmAwal: kmAwal,
          kmAkhir: kmAkhir,
          tanggal: '${now.year}-${_dua(now.month)}-${_dua(now.day)}',
          jam: '${_dua(now.hour)}:${_dua(now.minute)}:${_dua(now.second)}',
          keterangan: '',
          fotoStruk: '',
          kdUser: kdUser,
        );

    if (!mounted) {
      return;
    }

    if (hasil.isError) {
      setState(() => _mengirim = false);
      _notify(hasil.errorMessage ?? 'Perjalanan gagal diselesaikan.');
      return;
    }

    // Catatan lokal ikut ditutup dan data active loan segera dimuat ulang
    if (loanState != null) {
      await loanState.tutupPerjalanan(
        kdPeminjaman: loan.kdPeminjaman,
        kmAkhir: kmAkhir,
      );
      if (kdUser.isNotEmpty) {
        await loanState.loadActiveLoan(kdUser: kdUser);
      }
      await loanState.loadLoan(kdPeminjaman: loan.kdPeminjaman);
    }

    if (!mounted) {
      return;
    }

    _notify('Perjalanan selesai.');
    Navigator.of(context).pop(true);
  }

  /// Dua digit untuk bagian tanggal dan jam, mis. `07` untuk Juli.
  static String _dua(int nilai) => nilai.toString().padLeft(2, '0');

  void _notify(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final LoanState? loanState = LoanStateScope.maybeOf(context);
    final String jarakDisplay = _hitungJarakText(loanState);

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
            'Penyelesaian Perjalanan',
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
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(
                    Icons.check_circle,
                    color: Color(0xFF35A744),
                    size: 54,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Perjalanan telah selesai',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFF20252B),
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Jarak perjalanan tercatat otomatis sesuai rute perjalanan',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFF77818B),
                      fontSize: 9.5,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEAF3FF),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFD5E6FA)),
                    ),
                    child: Column(
                      children: [
                        const Text(
                          'Jarak Perjalanan',
                          style: TextStyle(
                            color: Color(0xFF65707A),
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          jarakDisplay,
                          style: const TextStyle(
                            color: Color(0xFF0B75D1),
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEAF3FF),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFD5E6FA)),
                    ),
                    child: _tanpaDriver
                        ? const Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Dikerjakan Sendiri Tanpa Driver',
                                style: TextStyle(
                                  color: Color(0xFF0B75D1),
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              SizedBox(height: 4),
                              Text(
                                'Perjalanan ini memakai motor tanpa driver, '
                                    'jadi Anda yang menutup perjalanannya '
                                    'sendiri. Silakan tekan tombol Selesaikan '
                                    'Peminjaman di bawah.',
                                style: TextStyle(
                                  color: Color(0xFF65707A),
                                  fontSize: 8.5,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          )
                        : const Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Dikerjakan oleh Driver',
                                style: TextStyle(
                                  color: Color(0xFF0B75D1),
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              SizedBox(height: 4),
                              Text(
                                'Pengajuan pengisian BBM/daya, input kilometer, dan '
                                'penyelesaian perjalanan sekarang dilakukan Driver. '
                                'Status di halaman ini berubah otomatis mengikuti '
                                'data dari Driver.',
                                style: TextStyle(
                                  color: Color(0xFF65707A),
                                  fontSize: 8.5,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    height: 44,
                    child: ElevatedButton(
                      onPressed: _mengirim ? null : _save,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _primaryBlue,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: const Color(0xFF9EC3E6),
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
                      child: _mengirim
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              _tanpaDriver ? 'Selesaikan Peminjaman' : 'Selesai',
                            ),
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
