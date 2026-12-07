import '../models/app_notification.dart';

/// Data notifikasi yang diselaraskan dengan database server.
final List<AppNotification> dummyNotifications = [
  AppNotification(
    id: 'notif-001',
    type: NotificationType.perjalananSelesai,
    title: 'Perjalanan Selesai',
    description:
        'Perjalanan dengan tujuan kulon progo telah diselesaikan dengan sukses.',
    time: '15.10 WIB',
    isRead: true,
    vehicle: const NotificationVehicle(
      type: 'Mobil Dinas',
      plateNumber: 'AA 123 Bmw',
      brand: 'supraaa',
    ),
    driver: const NotificationDriver(
      name: 'Yoyon',
      phone: '081',
      imageAsset: 'assets/img/profil.jpg',
    ),
    travel: const TravelDetail(
      departAt: '30 Oct 2026 - 14.00 WIB',
      arriveAt: '30 Oct 2026 - 15.10 WIB',
      destination: 'kulon progo',
      distance: '18 km',
    ),
  ),
  AppNotification(
    id: 'notif-002',
    type: NotificationType.pengajuanDisetujui,
    title: 'Pengajuan disetujui',
    description:
        'Pengajuan kendaraan Alva N3 untuk kegiatan di semarang telah disetujui oleh admin.',
    time: '15.27 WIB',
    isRead: false,
    vehicle: const NotificationVehicle(
      type: 'Motor Dinas',
      plateNumber: 'B 334 CC',
      brand: 'Alva N3',
    ),
    destination: 'semarang',
    dateRange: '30 Oct 2026',
  ),
  AppNotification(
    id: 'notif-003',
    type: NotificationType.driverDitugaskan,
    title: 'Driver telah ditugaskan',
    description:
        'Driver untuk peminjaman mobil Wow sudah ditentukan: Joko (089888009889).',
    time: '13.46 WIB',
    isRead: false,
    vehicle: const NotificationVehicle(
      type: 'Mobil Dinas',
      plateNumber: '1212hhh',
      brand: 'Wow',
    ),
    driver: const NotificationDriver(
      name: 'Joko',
      phone: '089888009889',
      imageAsset: 'assets/img/profil.jpg',
    ),
    dateRange: '30 Oct 2026',
  ),
];

/// Salinan data dummy agar state lokal tidak mengubah sumber global.
List<AppNotification> buildDummyNotifications() =>
    dummyNotifications.map((n) => n.copyWith()).toList();
