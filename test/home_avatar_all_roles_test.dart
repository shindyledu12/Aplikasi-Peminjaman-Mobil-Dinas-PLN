import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_plnmobile/models/admin_profile.dart';
import 'package:flutter_application_plnmobile/models/user_profile.dart';
import 'package:flutter_application_plnmobile/models/user_role.dart';
import 'package:flutter_application_plnmobile/pages/admin/admin_home_page.dart';
import 'package:flutter_application_plnmobile/pages/driver/driver_home_page.dart';
import 'package:flutter_application_plnmobile/pages/home_page.dart';
import 'package:flutter_application_plnmobile/state/admin_auth_state.dart';
import 'package:flutter_application_plnmobile/state/auth_state.dart';
import 'package:flutter_application_plnmobile/state/driver_task_state.dart';
import 'package:flutter_application_plnmobile/state/loan_state.dart';
import 'package:flutter_application_plnmobile/state/notification_state.dart';

void main() {
  group('Header Avatar Beranda untuk Semua Role', () {
    testWidgets('Beranda User menampilkan avatar dengan foto atau asset default', (
      WidgetTester tester,
    ) async {
      final auth = AuthState()
        ..signIn(
          role: UserRole.user,
          kdUser: 'USR002',
          user: dummyUserProfile.copyWith(
            name: 'Budi Santoso',
            avatarUrl: 'http://localhost/flutterpln-main/server/uploads/foto.jpg',
          ),
        );
      final loanState = LoanState();

      await tester.pumpWidget(
        AuthStateScope(
          state: auth,
          child: LoanStateScope(
            state: loanState,
            child: const MaterialApp(
              home: HomePage(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Halo, Budi Santoso'), findsOneWidget);
      expect(find.byType(ClipOval), findsWidgets);
    });

    testWidgets('Beranda Driver menampilkan avatar foto profil', (
      WidgetTester tester,
    ) async {
      final auth = AuthState()
        ..signIn(
          role: UserRole.driver,
          kdUser: 'DRV001',
          user: dummyUserProfile.copyWith(
            name: 'Joko Driver',
            avatarUrl: 'http://localhost/flutterpln-main/server/uploads/joko.jpg',
          ),
        );

      await tester.pumpWidget(
        AuthStateScope(
          state: auth,
          child: DriverTaskStateScope(
            state: DriverTaskState(),
            child: NotificationStateScope(
              state: NotificationState(),
              child: const MaterialApp(
                home: DriverHomePage(),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Halo, Joko Driver'), findsOneWidget);
      expect(find.byType(ClipOval), findsWidgets);
    });

    testWidgets('Beranda Admin menampilkan foto dan nama admin yang login dari state', (
      WidgetTester tester,
    ) async {
      final adminAuth = AdminAuthState()
        ..signIn(
          profile: dummyAdminProfile.copyWith(
            name: 'SuperAdmin Asli',
            avatarUrl: 'http://localhost/flutterpln-main/server/uploads/admin.jpg',
          ),
        );

      await tester.pumpWidget(
        AdminAuthStateScope(
          state: adminAuth,
          child: const MaterialApp(
            home: AdminHomePage(),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Halo, SuperAdmin Asli'), findsOneWidget);
      expect(find.text('SuperAdmin Asli'), findsOneWidget);
      expect(find.byType(ClipOval), findsWidgets);
    });
  });
}
