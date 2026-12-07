import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_plnmobile/pages/register_page.dart';
import 'package:flutter_application_plnmobile/services/api_auth_service.dart';
import 'package:flutter_application_plnmobile/services/data_result.dart';

class _MockAuthService extends ApiAuthService {
  _MockAuthService({this.shouldSucceed = true, this.errorMessage = 'Gagal'});

  final bool shouldSucceed;
  final String errorMessage;
  String? lastUsername;
  String? lastEmail;
  String? lastPassword;

  @override
  Future<DataResult<Map<String, dynamic>>> registerUser({
    required String username,
    required String email,
    required String password,
  }) async {
    lastUsername = username;
    lastEmail = email;
    lastPassword = password;

    if (shouldSucceed) {
      return const DataResult.success(<String, dynamic>{
        'kd_user': 'USR099',
        'user': 'newuser',
      });
    }

    return DataResult.error(errorMessage);
  }
}

void main() {
  tearDown(() {
    ApiAuthService.testFactory = null;
  });

  testWidgets('RegisterPage berhasil registrasi dan mengarahkan ke login', (tester) async {
    final mockService = _MockAuthService(shouldSucceed: true);
    ApiAuthService.testFactory = () => mockService;

    bool loginRequested = false;

    await tester.pumpWidget(
      MaterialApp(
        home: RegisterPage(
          onLoginRequested: () {
            loginRequested = true;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    expect(fields, findsNWidgets(4));

    await tester.enterText(fields.at(0), 'budi_baru');
    await tester.enterText(fields.at(1), 'budi_baru@example.com');
    await tester.enterText(fields.at(2), 'password123');
    await tester.enterText(fields.at(3), 'password123');

    await tester.tap(find.widgetWithText(ElevatedButton, 'Register'));
    await tester.pumpAndSettle();

    expect(mockService.lastUsername, 'budi_baru');
    expect(mockService.lastEmail, 'budi_baru@example.com');
    expect(mockService.lastPassword, 'password123');
    expect(loginRequested, isTrue);
  });

  testWidgets('RegisterPage menampilkan error bila registrasi gagal', (tester) async {
    final mockService = _MockAuthService(
      shouldSucceed: false,
      errorMessage: 'Username sudah digunakan. Silakan gunakan username lain.',
    );
    ApiAuthService.testFactory = () => mockService;

    bool loginRequested = false;

    await tester.pumpWidget(
      MaterialApp(
        home: RegisterPage(
          onLoginRequested: () {
            loginRequested = true;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'super');
    await tester.enterText(fields.at(1), 'super@example.com');
    await tester.enterText(fields.at(2), 'password123');
    await tester.enterText(fields.at(3), 'password123');

    await tester.tap(find.widgetWithText(ElevatedButton, 'Register'));
    await tester.pumpAndSettle();

    expect(loginRequested, isFalse);
    expect(find.text('Username sudah digunakan. Silakan gunakan username lain.'), findsWidgets);
  });
}
