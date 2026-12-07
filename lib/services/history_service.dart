import 'package:flutter/material.dart';

import '../data/history_data.dart';
import '../data/loan_request_data.dart';
import '../models/history_models.dart';
import '../models/loan_request.dart';
import 'data_result.dart';

export 'data_result.dart';

/// Kontrak sumber data. Implementasi dummy sekarang, tinggal tukar
/// implementasi ini ketika backend tersedia.
abstract class HistoryService {
  Future<DataResult<List<TripHistory>>> loadTrips();

  Future<DataResult<List<EnergyHistory>>> loadEnergy({
    required HistoryEnergyType type,
  });
}

class DummyHistoryService implements HistoryService {
  const DummyHistoryService();

  @override
  Future<DataResult<List<TripHistory>>> loadTrips() async {
    await Future<void>.delayed(const Duration(milliseconds: 120));
    if (dummyTripHistory.isEmpty) {
      return const DataResult.empty();
    }
    return DataResult.success(dummyTripHistory);
  }

  @override
  Future<DataResult<List<EnergyHistory>>> loadEnergy({
    required HistoryEnergyType type,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 120));
    final records = switch (type) {
      HistoryEnergyType.bbm => dummyBbmHistory,
      HistoryEnergyType.listrik => dummyElectricHistory,
    };
    if (records.isEmpty) {
      return const DataResult.empty();
    }
    return DataResult.success(records);
  }
}

abstract class LoanRequestService {
  Future<DataResult<List<LoanRequest>>> loadPendingApprovals();

  Future<DataResult<List<LoanRequest>>> loadSubmissions();

  /// Peminjaman yang sudah disetujui Admin.
  ///
  /// Dipakai kotak "Riwayat Disetujui" di Beranda.
  Future<DataResult<List<LoanRequest>>> loadApproved();

  /// Mengirim pengajuan peminjaman baru.
  ///
  /// Mengembalikan nomor peminjaman dari server, atau pesan error.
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
  });
}

class DummyLoanRequestService implements LoanRequestService {
  const DummyLoanRequestService();

  @override
  Future<DataResult<List<LoanRequest>>> loadPendingApprovals() async {
    await Future<void>.delayed(const Duration(milliseconds: 120));
    if (dummyPendingApprovals.isEmpty) {
      return const DataResult.empty();
    }
    return DataResult.success(dummyPendingApprovals);
  }

  @override
  Future<DataResult<List<LoanRequest>>> loadSubmissions() async {
    await Future<void>.delayed(const Duration(milliseconds: 120));
    if (dummySubmissions.isEmpty) {
      return const DataResult.empty();
    }
    return DataResult.success(dummySubmissions);
  }

  @override
  Future<DataResult<List<LoanRequest>>> loadApproved() async {
    await Future<void>.delayed(const Duration(milliseconds: 120));
    final disetujui = dummySubmissions
        .where((item) => item.status == LoanRequestStatus.disetujui)
        .toList();

    return disetujui.isEmpty
        ? const DataResult.empty()
        : DataResult.success(disetujui);
  }

  /// Versi offline: pengajuan dianggap langsung berhasil tanpa menyentuh
  /// server, supaya alur di aplikasi tetap bisa dijalankan tanpa backend.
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
  }) async => const DataResult.success('PNG-2026-0043');
}
