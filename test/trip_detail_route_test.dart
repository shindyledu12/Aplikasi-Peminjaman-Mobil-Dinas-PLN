import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_plnmobile/models/user_loan.dart';
import 'package:flutter_application_plnmobile/pages/trip_detail_page.dart';
import 'package:flutter_application_plnmobile/state/loan_state.dart';

import 'helpers/fake_data_services.dart';

/// Kartu rute di Detail Perjalanan menampilkan ringkasan visual rute
/// (asal, tujuan, status perjalanan, perkiraan jarak) tanpa embed peta.
void main() {
  setUpAll(useFakeDataServices);

  Future<void> bukaHalaman(WidgetTester tester, {UserLoan? loan}) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      LoanStateScope(
        state: LoanState(),
        child: MaterialApp(
          home: TripDetailPage(loan: loan ?? fakeDefaultUserLoan),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('kartu rute menampilkan asal, tujuan, dan perkiraan jarak', (
    WidgetTester tester,
  ) async {
    await bukaHalaman(tester);

    expect(find.text('Kantor PLN UP3 Magelang'), findsOneWidget);
    expect(find.text('Perkiraan Jarak'), findsOneWidget);
  });

  testWidgets('Lihat detail rute membuka modal detail rute', (
    WidgetTester tester,
  ) async {
    await bukaHalaman(tester);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Lihat detail rute'));
    await tester.pumpAndSettle();

    expect(find.text('Detail Rute Perjalanan'), findsOneWidget);
    expect(find.text('Asal'), findsOneWidget);
    expect(find.text('Estimasi'), findsOneWidget);
  });

  testWidgets('ketuk rute membuka modal Detail Rute', (
    WidgetTester tester,
  ) async {
    await bukaHalaman(tester);

    await tester.tap(find.text('Kantor PLN UP3 Magelang'));
    await tester.pumpAndSettle();

    expect(find.text('Detail Rute Perjalanan'), findsOneWidget);
    expect(find.text('Asal'), findsOneWidget);
    expect(find.text('Estimasi'), findsOneWidget);
  });
}
