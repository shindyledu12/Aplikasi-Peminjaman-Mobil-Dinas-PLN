import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/user_role.dart';
import '../services/api_auth_service.dart';
import '../state/admin_auth_state.dart';
import '../state/auth_state.dart';
import '../utils/app_navigation.dart';
import '../widgets/auth_widgets.dart';
import 'admin/admin_navigation.dart';
import 'driver/driver_shell_page.dart';
import 'register_page.dart';

const String dummyEmail = 'admin@pln.co.id';
const String dummyPassword = '12345678';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  static const Color _primaryBlue = Color(0xFF0B75D1);
  static const Color _outline = Color(0xFFDCE1E6);
  static const Color _brandBlue = Color(0xFF0057A8);

  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _obscurePassword = true;
  bool _isSubmitting = false;
  String? _loginError;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _loginError = null;
    });

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final email = _emailController.text.trim();
    final password = _passwordController.text;

    FocusManager.instance.primaryFocus?.unfocus();

    setState(() {
      _isSubmitting = true;
    });

    // Kredensial dicek oleh backend PHP di XAMPP (login.php), bukan lokal.
    final authState = AuthStateScope.maybeOf(context);
    final String? error;
    if (authState != null) {
      error = await authState.signInWithApi(email, password);
    } else {
      // Halaman dibuka tanpa AuthStateScope (misalnya pratinjau atau test).
      final result = await ApiAuthService().loginUser(
        user: email,
        password: password,
      );
      error = result.isSuccess ? null : (result.errorMessage ?? 'Login gagal.');
    }

    if (!mounted) {
      return;
    }

    setState(() {
      _isSubmitting = false;
      if (error != null) {
        _loginError = error;
      }
    });

    if (error != null) {
      return;
    }

    _bukaSesuaiRole();
  }

  /// Membuka area yang sesuai role akun yang baru saja masuk.
  ///
  /// Role dibaca dari [AuthState.userRole], yang nilainya berasal dari kolom
  /// `dt_user.role` lewat `login.php`. Tidak ada penentuan role dari email
  /// atau nama pengguna di sisi aplikasi, dan role yang tidak dikenal tidak
  /// pernah sampai ke sini karena sudah ditolak saat login.
  void _bukaSesuaiRole() {
    final AuthState? auth = AuthStateScope.maybeOf(context);
    if (auth == null) {
      // Halaman dibuka tanpa AuthStateScope (misalnya pratinjau atau test).
      openAppAsRoot(context);
      return;
    }

    switch (auth.userRole) {
      case UserRole.admin:
        // Data login yang sama diteruskan ke sesi Admin supaya area Admin
        // punya state tanpa perlu memanggil backend sekali lagi.
        final LoginResult? hasil = auth.lastLoginResult;
        if (hasil != null) {
          AdminAuthStateScope.maybeOf(context)?.adopsi(hasil);
        }
        openAdminAsRoot(context);
        return;

      case UserRole.driver:
        openDriverAsRoot(context);
        return;

      case UserRole.user:
        openAppAsRoot(context);
        return;

      // Role tidak dikenal tidak mungkin terjadi di sini karena [AuthState]
      // sudah menolak loginnya. Penjaga ini mencegah akses apa pun kalau
      // suatu saat aturan itu dilanggar.
      case null:
        setState(() {
          _loginError = UserRoleCode.pesanRoleTidakDikenal;
          _isSubmitting = false;
        });
    }
  }

  void _openRegister() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const RegisterPage()));
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Color(0xFF0B75D1),
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: Colors.white,
        resizeToAvoidBottomInset: true,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final horizontalPadding = constraints.maxWidth < 360
                  ? 16.0
                  : 20.0;
              final headerHeight = math.min(
                300.0,
                math.max(220.0, constraints.maxHeight * 0.38),
              );

              return SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Column(
                    children: [
                      AuthHeader(height: headerHeight),
                      Transform.translate(
                        offset: const Offset(0, -20),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: horizontalPadding,
                          ),
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Form(
                              key: _formKey,
                              child: Column(
                                children: [
                                  const AuthCardHandle(),
                                  const SizedBox(height: 20),
                                  AuthTextField(
                                    controller: _emailController,
                                    hintText: 'Email',
                                    icon: Icons.mail_outline,
                                    keyboardType: TextInputType.emailAddress,
                                    textInputAction: TextInputAction.next,
                                    validator: (value) {
                                      final text = value?.trim() ?? '';
                                      if (text.isEmpty) {
                                        return 'Email wajib diisi';
                                      }
                                      // Menerima format email maupun username
                                      // biasa, karena backend menerima keduanya.
                                      if (text.contains(' ') ||
                                          text.contains('@') &&
                                              !RegExp(
                                                r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
                                              ).hasMatch(text)) {
                                        return 'Format email tidak valid';
                                      }
                                      return null;
                                    },
                                  ),
                                  const SizedBox(height: 8),
                                  AuthTextField(
                                    controller: _passwordController,
                                    hintText: 'Password',
                                    icon: Icons.lock_outline,
                                    obscureText: _obscurePassword,
                                    textInputAction: TextInputAction.done,
                                    suffixIcon: IconButton(
                                      onPressed: () {
                                        setState(() {
                                          _obscurePassword = !_obscurePassword;
                                        });
                                      },
                                      icon: Icon(
                                        _obscurePassword
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                        size: 18,
                                        color: const Color(0xFF7D8791),
                                      ),
                                      tooltip: _obscurePassword
                                          ? 'Tampilkan password'
                                          : 'Sembunyikan password',
                                    ),
                                    validator: (value) {
                                      if (value == null || value.isEmpty) {
                                        return 'Password wajib diisi';
                                      }
                                      return null;
                                    },
                                    onFieldSubmitted: (_) => _submit(),
                                  ),
                                  const SizedBox(height: 14),
                                  if (_loginError != null) ...[
                                    Text(
                                      _loginError!,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: Color(0xFFD9534F),
                                        fontSize: 9,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                  ],
                                  SizedBox(
                                    width: double.infinity,
                                    height: 42,
                                    child: ElevatedButton(
                                      onPressed: _isSubmitting ? null : _submit,
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: _primaryBlue,
                                        foregroundColor: Colors.white,
                                        disabledBackgroundColor: const Color(
                                          0xFF9EC3E6,
                                        ),
                                        elevation: 0,
                                        padding: EdgeInsets.zero,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        textStyle: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      child: _isSubmitting
                                          ? const SizedBox(
                                              width: 16,
                                              height: 16,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Colors.white,
                                              ),
                                            )
                                          : const Text('Login'),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  SizedBox(
                                    width: double.infinity,
                                    height: 42,
                                    child: OutlinedButton(
                                      onPressed: _openRegister,
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: _primaryBlue,
                                        side: const BorderSide(color: _outline),
                                        padding: EdgeInsets.zero,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        textStyle: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      child: const Text('Register'),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: _openRegister,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 10,
                                      ),
                                      child: Text.rich(
                                        const TextSpan(
                                          text: 'Belum Punya Akun? ',
                                          style: TextStyle(
                                            color: Color(0xFF0B75D1),
                                            fontSize: 8,
                                          ),
                                          children: [
                                            TextSpan(
                                              text: 'Register Now',
                                              style: TextStyle(
                                                color: Color(0xFFE60000),
                                                fontSize: 8,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ],
                                        ),
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'PT PLN (Persero)',
                        style: TextStyle(
                          color: _brandBlue,
                          fontSize: 9,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
