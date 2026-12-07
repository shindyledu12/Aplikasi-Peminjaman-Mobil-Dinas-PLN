import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_plnmobile/pages/admin/admin_fuel_approval_page.dart';
import 'package:flutter_application_plnmobile/state/admin_filling_state.dart';

void main() {
  Widget buildTestWidget({AdminFillingState? state}) {
    return MaterialApp(
      home: AdminFillingStateScope(
        state: state ?? AdminFillingState(),
        child: const AdminFuelApprovalPage(),
      ),
    );
  }

  group('AdminFuelApprovalPage Tests', () {
    testWidgets('menampilkan judul AppBar dan filter status', (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      expect(find.text('Pengajuan BBM Driver'), findsOneWidget);
      expect(find.text('Menunggu'), findsOneWidget);
      expect(find.text('Disetujui'), findsOneWidget);
      expect(find.text('Ditolak'), findsOneWidget);
    });

    testWidgets('dapat berpindah antar filter tab status', (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      // Tap Disetujui
      await tester.tap(find.text('Disetujui'));
      await tester.pumpAndSettle();
      expect(find.text('Tidak ada pengajuan (Disetujui)'), findsOneWidget);

      // Tap Ditolak
      await tester.tap(find.text('Ditolak'));
      await tester.pumpAndSettle();
      expect(find.text('Tidak ada pengajuan (Ditolak)'), findsOneWidget);

      // Kembali ke Menunggu
      await tester.tap(find.text('Menunggu'));
      await tester.pumpAndSettle();
      expect(find.text('Tidak ada pengajuan (Menunggu)'), findsOneWidget);
    });

    testWidgets('tombol kembali dapat ditekan', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => Navigator.of(ctx).push(
                  MaterialPageRoute(builder: (_) => const AdminFuelApprovalPage()),
                ),
                child: const Text('Buka'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Buka'));
      await tester.pumpAndSettle();
      expect(find.byType(AdminFuelApprovalPage), findsOneWidget);

      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      expect(find.byType(AdminFuelApprovalPage), findsNothing);
    });
  });
}
