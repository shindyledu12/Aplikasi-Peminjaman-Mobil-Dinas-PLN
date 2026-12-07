import 'package:flutter/widgets.dart';

import '../state/auth_state.dart';

/// Identitas driver dari akun yang sedang login.
///
/// Mengembalikan kode driver (`kd_driver`, mis. "A001"), kode user
/// (`dt_user.kd_user`, mis. "DRV001"), nama, dan nomor telepon milik akun
/// yang aktif.
///
/// Kode driver dipakai untuk menyaring penugasan. Kalau backend belum
/// mengirimnya, nama dan nomor telepon dipakai sebagai identitas cadangan
/// untuk mencocokkan akun ini ke baris `dt_driver`-nya.
({String kdDriver, String kdUser, String nama, String noTelp}) driverIdentity(
  BuildContext context,
) {
  final AuthState? auth = AuthStateScope.maybeOf(context);
  return (
    kdDriver: auth?.kdDriver ?? '',
    kdUser: auth?.kdUser ?? '',
    nama: auth?.user?.name ?? '',
    noTelp: auth?.user?.phone ?? '',
  );
}
