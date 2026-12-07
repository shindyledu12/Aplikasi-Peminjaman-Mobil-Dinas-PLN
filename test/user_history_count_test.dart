import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_plnmobile/models/history_models.dart';
import 'package:flutter_application_plnmobile/models/user_profile.dart';
import 'package:flutter_application_plnmobile/models/user_role.dart';
import 'package:flutter_application_plnmobile/pages/history_page.dart';
import 'package:flutter_application_plnmobile/services/api_history_service.dart';
import 'package:flutter_application_plnmobile/state/auth_state.dart';
import 'package:flutter_application_plnmobile/state/loan_state.dart';
import 'package:flutter_application_plnmobile/widgets/trip_history_card.dart';

class _MockHistoryService implements HistoryService {
  const _MockHistoryService(this.trips);
  final List<TripHistory> trips;

  @override
  Future<DataResult<List<TripHistory>>> loadTrips() async {
    if (trips.isEmpty) {
      return const DataResult<List<TripHistory>>.empty();
    }
    return DataResult<List<TripHistory>>.success(trips);
  }

  @override
  Future<DataResult<List<EnergyHistory>>> loadEnergy({
    required HistoryEnergyType type,
  }) async {
    return const DataResult<List<EnergyHistory>>.empty();
  }
}

void main() {
  group('Riwayat Akun Baru Tests', () {
    test('LoanState.loadHistoryCount dengan akun baru menghasilkan riwayat 0', () async {
      final state = LoanState();
      final service = _MockHistoryService(const []);

      await state.loadHistoryCount(kdUser: 'USR_BARU', service: service);

      expect(state.historyCount, equals(0));
    });

    testWidgets('HistoryPage untuk akun baru menampilkan empty state riwayat kosong', (
      WidgetTester tester,
    ) async {
      final auth = AuthState()
        ..signIn(
          role: UserRole.user,
          kdUser: 'USR999',
          user: dummyUserProfile.copyWith(
            name: 'Akun Baru',
            email: 'baru@gmail.com',
          ),
        );
      final loanState = LoanState();

      await tester.pumpWidget(
        AuthStateScope(
          state: auth,
          child: LoanStateScope(
            state: loanState,
            child: const MaterialApp(
              home: HistoryPage(
                service: _MockHistoryService([]),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(TripHistoryCard), findsNothing);
      expect(find.textContaining('Belum ada riwayat'), findsOneWidget);
    });
  });
}
