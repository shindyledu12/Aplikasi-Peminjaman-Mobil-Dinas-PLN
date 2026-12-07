import '../models/vehicle_maintenance.dart';

/// Catatan perawatan kendaraan yang diselaraskan dengan database server.
const List<VehicleMaintenance> dummyVehicleMaintenance = [
  // Kendaraan server (dt_kendaraan)
  VehicleMaintenance(
    vehicleCode: '111',
    title: 'Service rutin & ganti oli',
    date: '10 Nov 2026',
    status: MaintenanceStatus.selesai,
  ),
  VehicleMaintenance(
    vehicleCode: '111',
    title: 'Pengecekan rem & tekanan ban',
    date: '15 Okt 2026',
    status: MaintenanceStatus.selesai,
  ),
  VehicleMaintenance(
    vehicleCode: '222',
    title: 'Ganti oli mesin',
    date: '05 Nov 2026',
    status: MaintenanceStatus.selesai,
  ),
  VehicleMaintenance(
    vehicleCode: '333',
    title: 'Pemeriksaan sistem kelistrikan',
    date: '18 Okt 2026',
    status: MaintenanceStatus.selesai,
  ),
  VehicleMaintenance(
    vehicleCode: 'M004',
    title: 'Tune-up berkala',
    date: '02 Nov 2026',
    status: MaintenanceStatus.selesai,
  ),
  VehicleMaintenance(
    vehicleCode: 'M008',
    title: 'Pemeriksaan ban & spooring',
    date: '14 Okt 2026',
    status: MaintenanceStatus.selesai,
  ),
  VehicleMaintenance(
    vehicleCode: 'MT01',
    title: 'Pengecekan baterai & sistem kelistrikan EV',
    date: '28 Okt 2026',
    status: MaintenanceStatus.selesai,
  ),

  // Entri legacy dummy untuk kompatibilitas unit test
  VehicleMaintenance(
    vehicleCode: 'KDN-001',
    title: 'Service rutin',
    date: '10 Des 2025',
    status: MaintenanceStatus.selesai,
  ),
  VehicleMaintenance(
    vehicleCode: 'KDN-001',
    title: 'Ganti oli',
    date: '12 Sep 2025',
    status: MaintenanceStatus.selesai,
  ),
  VehicleMaintenance(
    vehicleCode: 'KDN-001',
    title: 'Cek rem & ban',
    date: '20 Jun 2025',
    status: MaintenanceStatus.selesai,
  ),
  VehicleMaintenance(
    vehicleCode: 'KDN-002',
    title: 'Ganti oli',
    date: '05 Nov 2025',
    status: MaintenanceStatus.selesai,
  ),
  VehicleMaintenance(
    vehicleCode: 'KDN-003',
    title: 'Pemasangan aki baru',
    date: '18 Jan 2026',
    status: MaintenanceStatus.berjalan,
  ),
  VehicleMaintenance(
    vehicleCode: 'KDM-001',
    title: 'Servis/setir',
    date: '02 Feb 2026',
    status: MaintenanceStatus.selesai,
  ),
  VehicleMaintenance(
    vehicleCode: 'KDM-002',
    title: 'Ganti ban',
    date: '14 Jan 2026',
    status: MaintenanceStatus.berjalan,
  ),
];

/// Catatan perawatan milik satu kendaraan.
List<VehicleMaintenance> maintenanceOf(String vehicleCode) =>
    dummyVehicleMaintenance
        .where((item) => item.vehicleCode == vehicleCode)
        .toList();
