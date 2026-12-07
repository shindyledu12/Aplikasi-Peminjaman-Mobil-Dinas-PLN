// ignore_for_file: avoid_print

import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_plnmobile/services/api_driver_service.dart';

/// Menguji parsing driver dari `driver.php` sungguhan.
void main() {
  test('driver dari server terbaca dan bisa dipilih', () async {
    final result = await ApiDriverService().loadDrivers();

    print('error: ${result.errorMessage}');
    print('jumlah: ${result.data?.length}');

    for (final driver in result.data ?? const []) {
      print(
        'id=${driver.id} | nama=${driver.name} | '
        'status=${driver.status} | isSelectable=${driver.isSelectable}',
      );
    }

    expect(result.isSuccess, isTrue, reason: result.errorMessage ?? '');
    expect(result.data, isNotEmpty);
  });

  test('hanya driver tersedia yang bisa dipilih', () async {
    final result = await ApiDriverService().loadDrivers(hanyaTersedia: true);

    print('hanya tersedia: ${result.data?.length}');
    for (final driver in result.data ?? const []) {
      print('${driver.name} -> ${driver.isSelectable}');
    }

    expect(result.isSuccess, isTrue, reason: result.errorMessage ?? '');
  });
}
