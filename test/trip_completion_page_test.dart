import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_plnmobile/data/vehicle_data.dart';
import 'package:flutter_application_plnmobile/models/user_loan.dart';
import 'package:flutter_application_plnmobile/pages/trip_completion_page.dart';

void main() {
  testWidgets('TripCompletionPage tidak lagi menampilkan input KM Awal dan KM Akhir serta menampilkan jarak langsung', (tester) async {
    final loan = UserLoan(
      kdPeminjaman: 'PJM202611040001',
      vehicle: dummyVehicles.first,
      borrowerName: 'User Test',
      borrowerPhone: '08123456789',
      startDate: '2026-11-04',
      startTime: '08:00',
      returnDate: '2026-11-04',
      returnTime: '17:00',
      destination: 'Klaten',
      status: UserLoanStatus.berjalan,
      lokasiJemput: 'Magelang',
      jarakKm: 48.96,
      trip: const UserTrip(
        id: 'PRJ001',
        status: 'BERANGKAT',
        kmAwal: 1200.0,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: TripCompletionPage(loan: loan),
      ),
    );
    await tester.pumpAndSettle();

    // Pastikan label KM Awal dan KM Akhir sudah terhapus
    expect(find.text('KM Awal'), findsNothing);
    expect(find.text('KM Akhir'), findsNothing);
    expect(find.text('Kilometer'), findsNothing);

    // Pastikan Jarak Perjalanan muncul dan terisi otomatis sesuai perkiraan jarak (49.0 Km)
    expect(find.text('Jarak Perjalanan'), findsOneWidget);
    expect(find.text('49.0 Km'), findsOneWidget);
  });
}
