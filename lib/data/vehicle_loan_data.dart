import '../models/admin_dashboard.dart';
import '../models/vehicle.dart';
import '../models/vehicle_loan.dart';

const Vehicle _innova = Vehicle(
  name: 'Toyota Innova',
  code: 'KDN-001',
  plateNumber: 'AB 123 XX',
  type: VehicleType.mobil,
  status: VehicleStatus.tersedia,
  imageAsset: 'assets/img/mobil.png',
  capacity: 7,
);

const Vehicle _lifan = Vehicle(
  name: 'Lifan',
  code: 'KDM-001',
  plateNumber: 'AB 123 XX',
  type: VehicleType.motor,
  status: VehicleStatus.tersedia,
  imageAsset: 'assets/img/motor.jpeg',
  capacity: 2,
);

const Vehicle _alva = Vehicle(
  name: 'Alva N3',
  code: 'MT01',
  plateNumber: 'B 334 CC',
  type: VehicleType.motor,
  status: VehicleStatus.tersedia,
  imageAsset: 'assets/img/motor.jpeg',
  capacity: 2,
  energyType: VehicleEnergyType.listrik,
);

const Vehicle _bf = Vehicle(
  name: 'BF',
  code: 'M003',
  plateNumber: 'AA 123 BH',
  type: VehicleType.motor,
  status: VehicleStatus.tersedia,
  imageAsset: 'assets/img/motor.jpeg',
  photoPath: 'asset/images/kendaraan/1b8fa2a6c63f31b8cff6d20ca90c50b1.jpg',
  capacity: 1,
);

const Vehicle _supraaa = Vehicle(
  name: 'supraaa',
  code: 'M008',
  plateNumber: 'AA 123 Bmw',
  type: VehicleType.mobil,
  status: VehicleStatus.tersedia,
  imageAsset: 'assets/img/mobil.png',
  photoPath: 'asset/images/kendaraan/b992ecb229420b63e4fe7ae5375f9fcc.png',
  capacity: 1,
);

const Vehicle _wow = Vehicle(
  name: 'Wow',
  code: '111',
  plateNumber: '1212hhh',
  type: VehicleType.mobil,
  status: VehicleStatus.tersedia,
  imageAsset: 'assets/img/mobil.png',
  photoPath: 'asset/images/kendaraan/f0d2dbaa3abd649c90dcc638679291ab.png',
  capacity: 9,
);

/// Data peminjaman yang diselaraskan dengan database server (dt_peminjaman).
const List<VehicleLoan> dummyVehicleLoans = [
  VehicleLoan(
    id: 'PJM202610300008',
    vehicle: _alva,
    borrowerName: 'Budi Santoso',
    borrowerPhone: '087999999999',
    startDate: '30 Oct 2026',
    startTime: '15:27',
    returnDate: '30 Oct 2026',
    returnTime: '18:00',
    destination: 'semarang',
    status: AdminLoanStatus.disetujui,
  ),
  VehicleLoan(
    id: 'PJM202610300007',
    vehicle: _bf,
    borrowerName: 'Budi Santoso',
    borrowerPhone: '087999999999',
    startDate: '30 Oct 2026',
    startTime: '15:21',
    returnDate: '30 Oct 2026',
    returnTime: '17:00',
    destination: 'Temanggung',
    status: AdminLoanStatus.disetujui,
  ),
  VehicleLoan(
    id: 'PJM202610300006',
    vehicle: _supraaa,
    borrowerName: 'Budi Santoso',
    borrowerPhone: '087999999999',
    startDate: '30 Oct 2026',
    startTime: '15:08',
    returnDate: '30 Oct 2026',
    returnTime: '17:00',
    destination: 'kulon progo',
    status: AdminLoanStatus.disetujui,
    driverId: 'UP3.00',
  ),
  VehicleLoan(
    id: 'PJM202610300005',
    vehicle: _alva,
    borrowerName: 'Budi Santoso',
    borrowerPhone: '087999999999',
    startDate: '30 Oct 2026',
    startTime: '14:49',
    returnDate: '30 Oct 2026',
    returnTime: '17:00',
    destination: 'Jogja Airport Resto',
    status: AdminLoanStatus.disetujui,
  ),
  VehicleLoan(
    id: 'PJM202610300004',
    vehicle: _wow,
    borrowerName: 'Budi Santoso',
    borrowerPhone: '087999999999',
    startDate: '30 Oct 2026',
    startTime: '13:46',
    returnDate: '30 Oct 2026',
    returnTime: '16:00',
    destination: 'regresi driver',
    status: AdminLoanStatus.disetujui,
    driverId: 'A001',
  ),

  // Entri legacy dummy untuk kompatibilitas unit test
  VehicleLoan(
    id: 'PLN-2026-0001',
    vehicle: _innova,
    borrowerName: 'Budi Santoso',
    borrowerPhone: '085xxxxxxxx',
    startDate: '14 Sep 2026',
    startTime: '08:00',
    returnDate: '14 Sep 2026',
    returnTime: '16:00',
    destination: 'Batik, kuliner magelang',
    status: AdminLoanStatus.menunggu,
  ),
  VehicleLoan(
    id: 'PLN-2026-0002',
    vehicle: _lifan,
    borrowerName: 'Siti Aminah',
    borrowerPhone: '085xxxxxxxx',
    startDate: '21 Sep 2026',
    startTime: '08:00',
    returnDate: '21 Sep 2026',
    returnTime: '13:00',
    destination: 'PLN Borobudur',
    status: AdminLoanStatus.menunggu,
  ),
  VehicleLoan(
    id: 'PLN-2026-0003',
    vehicle: _innova,
    borrowerName: 'Prabowo',
    borrowerPhone: '085xxxxxxxx',
    startDate: '12 Sep 2026',
    startTime: '08:00',
    returnDate: '12 Sep 2026',
    returnTime: '16:00',
    destination: 'Batik, kuliner magelang',
    status: AdminLoanStatus.disetujui,
    driverId: 'DRV-001',
  ),
  VehicleLoan(
    id: 'PLN-2026-0004',
    vehicle: _lifan,
    borrowerName: 'Ucup Markucup',
    borrowerPhone: '085xxxxxxxx',
    startDate: '13 Sep 2026',
    startTime: '08:00',
    returnDate: '13 Sep 2026',
    returnTime: '16:00',
    destination: 'PLN Borobudur',
    status: AdminLoanStatus.disetujui,
  ),
];
