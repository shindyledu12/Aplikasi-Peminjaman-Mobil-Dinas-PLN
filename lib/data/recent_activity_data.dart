import '../models/recent_activity.dart';

/// Data aktivitas terakhir yang diselaraskan dengan database server.
const List<RecentActivityGroup> dummyRecentActivityGroups = [
  RecentActivityGroup(
    title: 'Hari ini, 16 Nov 2026',
    items: [
      RecentActivity(
        vehicleName: 'Mobil - Avanza',
        dateTime: '16 Nov 2026, 08:15',
        status: RecentActivityStatus.menunggu,
      ),
      RecentActivity(
        vehicleName: 'Mobil - Wow',
        dateTime: '16 Nov 2026, 08:04',
        status: RecentActivityStatus.ditolak,
      ),
    ],
  ),
  RecentActivityGroup(
    title: '30 Oct 2026',
    items: [
      RecentActivity(
        vehicleName: 'Motor - Alva N3',
        dateTime: '30 Oct 2026, 15:27',
        status: RecentActivityStatus.disetujui,
      ),
      RecentActivity(
        vehicleName: 'Motor - BF',
        dateTime: '30 Oct 2026, 15:21',
        status: RecentActivityStatus.disetujui,
      ),
      RecentActivity(
        vehicleName: 'Mobil - supraaa',
        dateTime: '30 Oct 2026, 15:08',
        status: RecentActivityStatus.selesai,
      ),
      RecentActivity(
        vehicleName: 'Motor - Alva N3',
        dateTime: '30 Oct 2026, 14:49',
        status: RecentActivityStatus.disetujui,
      ),
    ],
  ),
  RecentActivityGroup(
    title: '21 Oct 2026',
    items: [
      RecentActivity(
        vehicleName: 'Mobil - BMW',
        dateTime: '21 Oct 2026, 08:22',
        status: RecentActivityStatus.selesai,
      ),
    ],
  ),
];
