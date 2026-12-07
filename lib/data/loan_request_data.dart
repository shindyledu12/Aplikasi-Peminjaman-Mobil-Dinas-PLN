import '../models/loan_request.dart';

/// Pengajuan aktif yang diselaraskan dengan database server.
const List<LoanRequest> dummySubmissions = [
  LoanRequest(
    number: 'PJM202610300008',
    vehicleName: 'Motor - Alva N3',
    vehicleCode: 'MT01',
    plateNumber: 'B 334 CC',
    purpose: 'Kegiatan monitoring lapangan',
    destination: 'semarang',
    submittedAt: '30 Oct 2026, 15:27',
    borrowDate: '30 Oct 2026',
    returnDate: '30 Oct 2026',
    status: LoanRequestStatus.disetujui,
  ),
];

/// Pengajuan yang menunggu persetujuan yang diselaraskan dengan database server.
const List<LoanRequest> dummyPendingApprovals = [
  LoanRequest(
    number: 'PJM202611160001',
    vehicleName: 'Mobil - Wow',
    vehicleCode: '111',
    plateNumber: '1212hhh',
    purpose: 'Uji Koneksi Server Kantor',
    destination: 'Kantor Wilayah Semarang',
    submittedAt: '16 Nov 2026, 08:04',
    borrowDate: '20 Nov 2026',
    returnDate: '21 Nov 2026',
    status: LoanRequestStatus.menungguPersetujuan,
  ),
];
