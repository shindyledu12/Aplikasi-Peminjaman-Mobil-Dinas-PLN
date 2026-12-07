import 'package:flutter/material.dart';

import '../models/admin_dashboard.dart';
import '../models/vehicle.dart';

/// Data dummy dashboard Beranda Admin.
const List<AdminStat> dummyAdminStats = [
  AdminStat(
    icon: Icons.directions_car,
    title: 'Peminjaman Mobil',
    value: 5,
    caption: 'Menunggu persetujuan',
    tint: AdminStatTint.biru,
  ),
  AdminStat(
    icon: Icons.two_wheeler,
    title: 'Peminjaman Motor',
    value: 3,
    caption: 'Menunggu persetujuan',
    tint: AdminStatTint.hijau,
  ),
  AdminStat(
    icon: Icons.local_gas_station_rounded,
    title: 'Pengajuan BBM',
    value: 2,
    caption: 'Dari driver',
    tint: AdminStatTint.merah,
  ),
  AdminStat(
    icon: Icons.bolt_rounded,
    title: 'Pengajuan Daya',
    value: 6,
    caption: 'Kendaraan listrik',
    tint: AdminStatTint.kuning,
  ),
];

/// Daftar peminjaman terbaru sesuai desain.
const List<AdminLoan> dummyAdminLoans = [
  AdminLoan(
    vehicleName: 'Mobil - Avanza',
    vehicleType: VehicleType.mobil,
    dateTime: '12 Sep 2026, 08:15',
    status: AdminLoanStatus.menunggu,
  ),
  AdminLoan(
    vehicleName: 'Motor - Honda Beat',
    vehicleType: VehicleType.motor,
    dateTime: '12 Sep 2026, 10:15',
    status: AdminLoanStatus.menunggu,
  ),
  AdminLoan(
    vehicleName: 'Mobil - Toyota Inova',
    vehicleType: VehicleType.mobil,
    dateTime: '11 Sep 2026, 09:20',
    status: AdminLoanStatus.disetujui,
  ),
];

/// Daftar peminjaman terbaru dari server 10.4.70.31 (database modin: dt_peminjaman).
const List<AdminLoan> serverAdminLoans = [
  AdminLoan(
    id: 'PJM202612020002',
    vehicleName: 'Mobil - mantap',
    vehicleType: VehicleType.mobil,
    dateTime: '02 Dec 2026, 08:38',
    status: AdminLoanStatus.selesai,
  ),
  AdminLoan(
    id: 'PJM202612020001',
    vehicleName: 'Mobil - Avanza',
    vehicleType: VehicleType.mobil,
    dateTime: '02 Dec 2026, 08:11',
    status: AdminLoanStatus.selesai,
  ),
  AdminLoan(
    id: 'PJM202611300004',
    vehicleName: 'Mobil - BMW',
    vehicleType: VehicleType.mobil,
    dateTime: '30 Nov 2026, 15:55',
    status: AdminLoanStatus.selesai,
  ),
  AdminLoan(
    id: 'PJM202611300003',
    vehicleName: 'Mobil - BMW',
    vehicleType: VehicleType.mobil,
    dateTime: '30 Nov 2026, 15:50',
    status: AdminLoanStatus.selesai,
  ),
  AdminLoan(
    id: 'PJM202611300002',
    vehicleName: 'Motor - revo x',
    vehicleType: VehicleType.motor,
    dateTime: '30 Nov 2026, 15:45',
    status: AdminLoanStatus.selesai,
  ),
];
