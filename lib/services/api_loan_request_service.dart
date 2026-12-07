import 'package:flutter/material.dart';

import '../models/loan_request.dart';
import 'api_client.dart';
import 'history_service.dart';

/// Kode status di `dt_peminjaman` yang dipakai sebagai filter server.
///
/// Nilainya bukan enum baru, tapi kode yang sudah dipakai backend:
/// `P` menunggu persetujuan atasan, `D` disetujui (perjalanan belum
/// dimulai), `S` selesai, `T` ditolak.
abstract class LoanRequestStatusFilter {
  static const String menungguPersetujuan = 'P';
  static const String disetujui = 'D';
}

/// Implementasi [LoanRequestService] yang membaca `dt_peminjaman`.
///
/// Dipakai halaman "Pengajuan" dan "Menunggu Persetujuan" milik user biasa.
class ApiLoanRequestService implements LoanRequestService {
  ApiLoanRequestService({ApiClient? client, this.kdUser})
    : _client = client ?? ApiClient();

  final ApiClient _client;

  /// Kode user dari database (`dt_user.kd_user`).
  final String? kdUser;

  /// Hanya untuk widget test: kalau diisi, [create] memakai hasil factory ini.
  static LoanRequestService Function(String? kdUser)? testFactory;

  /// Membuat service sesuai [testFactory], atau service HTTP biasa.
  static LoanRequestService create(String? kdUser) =>
      testFactory?.call(kdUser) ?? ApiLoanRequestService(kdUser: kdUser);

  /// Mengirim pengajuan peminjaman baru ke server.
  ///
  /// [tanggalMulai] dan [tanggalSelesai] harus format `YYYY-MM-DD`, sedangkan
  /// [jamMulai] dan [jamSelesai] format `HH:MM:SS`, mengikuti kolom
  /// `date`/`time` di `dt_peminjaman`.
  ///
  /// Mengembalikan nomor peminjaman dari server, atau pesan error.
  @override
  Future<DataResult<String>> submitLoan({
    required String kdUser,
    required String kdKendaraan,
    required DateTime tanggalMulai,
    required DateTime tanggalSelesai,
    required TimeOfDay jamMulai,
    required TimeOfDay jamSelesai,
    required String tujuan,
    String? keperluan,
    int? jumlahPenumpang,
  }) async {
    final String pengirim = kdUser.isNotEmpty ? kdUser : (this.kdUser ?? '');

    if (pengirim.isEmpty) {
      return const DataResult.error('Anda harus login sebelum mengajukan.');
    }

    if (kdKendaraan.isEmpty) {
      return const DataResult.error('Pilih kendaraan terlebih dahulu.');
    }

    try {
      final Map<String, dynamic> body = await _client.post(
        'peminjaman.php',
        body: {
          'kd_user': pengirim,
          'kd_kendaraan': kdKendaraan,
          'tanggal_mulai': _tanggal(tanggalMulai),
          'tanggal_selesai': _tanggal(tanggalSelesai),
          'jam_mulai': _jam(jamMulai),
          'jam_selesai': _jam(jamSelesai),
          'tujuan': tujuan,
          if (keperluan != null && keperluan.isNotEmpty) 'keperluan': keperluan,
          if (jumlahPenumpang != null && jumlahPenumpang > 0)
            'jumlah_penumpang': jumlahPenumpang,
        },
      );

      final data = body['data'];
      final nomor = data is Map<String, dynamic>
          ? _teks(data['kd_peminjaman'], '')
          : '';

      return DataResult.success(nomor.isEmpty ? '-' : nomor);
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  static String _tanggal(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';

  static String _jam(TimeOfDay value) =>
      '${value.hour.toString().padLeft(2, '0')}:'
      '${value.minute.toString().padLeft(2, '0')}:00';

  /// Pengajuan yang sudah dikirim dan masih menunggu keputusan atasan
  /// (status `P` di `dt_peminjaman`).
  ///
  /// Dipakai kartu "Menunggu Persetujuan" di Beranda dan halaman antrean.
  @override
  Future<DataResult<List<LoanRequest>>> loadPendingApprovals() =>
      _load(status: LoanRequestStatusFilter.menungguPersetujuan);

  /// Pengajuan yang sudah disetujui atasan (status `D`).
  ///
  /// Status `D` berarti disetujui, BUKAN selesai dan BUKAN sedang bepergian:
  /// perjalanan baru berjalan setelah pengguna menekan "Mulai Perjalanan",
  /// dan baru berstatus `S` setelah perjalanan ditutup. Perjalanan yang sudah
  /// selesai tidak ikut di sini.
  @override
  Future<DataResult<List<LoanRequest>>> loadApproved() =>
      _load(status: LoanRequestStatusFilter.disetujui);

  @override
  Future<DataResult<List<LoanRequest>>> loadSubmissions() => _load();

  Future<DataResult<List<LoanRequest>>> _load({String? status}) async {
    try {
      final Map<String, dynamic> body = await _client.get(
        'peminjaman.php',
        query: {
          'kd_user': kdUser?.isNotEmpty == true ? kdUser : null,
          'status': ?status,
        },
      );

      final data = body['data'];
      if (data is! List) {
        return const DataResult.error('Data pengajuan tidak terbaca.');
      }

      final items = <LoanRequest>[];
      for (final item in data) {
        if (item is Map<String, dynamic>) {
          items.add(_parse(item));
        }
      }

      return items.isEmpty
          ? const DataResult.empty()
          : DataResult.success(items);
    } on ApiException catch (e) {
      return DataResult.error(e.message);
    }
  }

  static LoanRequest _parse(Map<String, dynamic> json) => LoanRequest(
    number: _teks(json['kd_peminjaman'], '-'),
    vehicleName: _teks(json['vehicleName'], '-'),
    vehicleCode: _teks(json['kd_kendaraan'], '-'),
    plateNumber: _teks(json['plateNumber'], '-'),
    purpose: _teks(json['keperluan'], '-'),
    destination: _teks(json['tujuan'], '-'),
    submittedAt: _teks(json['submittedAt'], '-'),
    borrowDate: _teks(json['startDate'], '-'),
    returnDate: _teks(json['returnDate'], '-'),
    // `statusPeminjaman()` di backend mengirim 'menunggu', 'disetujui',
    // 'ditolak', atau 'selesai' (peminjaman yang perjalanannya sudah
    // kembali). Tanpa cabang 'selesai', pengajuan yang sudah selesai
    // ikut jatuh ke default dan tampil "Menunggu Persetujuan" di Beranda.
    status: switch ('${json['status'] ?? ''}') {
      'disetujui' => LoanRequestStatus.disetujui,
      'ditolak' => LoanRequestStatus.ditolak,
      'selesai' => LoanRequestStatus.selesai,
      _ => LoanRequestStatus.menungguPersetujuan,
    },
    catatan: _nullable(json['catatan'] ?? json['alasan_penolakan']),
  );

  static String? _nullable(Object? value) {
    final text = _teks(value, '');
    return text.isEmpty || text == '-' ? null : text;
  }

  static String _teks(Object? value, String fallback) {
    final text = '$value'.trim();
    return text.isEmpty || text == 'null' ? fallback : text;
  }
}
