import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../utils/api_config.dart';

/// Error yang dilempar ketika request ke API gagal.
///
/// [message] sudah aman untuk ditampilkan ke pengguna karena diambil
/// dari field `message` yang dikirim backend.
class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// Pembungkus satu pintu untuk semua request ke backend.
///
/// Tujuannya:
/// - Base URL hanya ditulis sekali (di [ApiConfig]).
/// - Timeout, error jaringan, dan error server diterjemahkan jadi
///   [ApiException] dengan pesan berbahasa Indonesia.
/// - Seluruh aplikasi cukup memanggil [get], [post], [put], [delete].
class ApiClient {
  ApiClient({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _baseUrl = baseUrl ?? ApiConfig.baseUrl;

  final http.Client _client;
  final String _baseUrl;

  /// Headers bawaan untuk setiap request.
  Map<String, String> get _headers => const {
    'Content-Type': 'application/json; charset=utf-8',
    'Accept': 'application/json',
  };

  /// Membangun URL lengkap dari nama file endpoint.
  ///
  /// Contoh: `url('login.php')` -> `http://10.4.70.31/flutterpln_api/api/login.php`
  Uri _uri(String endpoint, [Map<String, dynamic>? query]) =>
      Uri.parse('$_baseUrl/$endpoint').replace(
        queryParameters: query?.map((key, value) => MapEntry(key, '$value')),
      );

  Future<Map<String, dynamic>> get(
    String endpoint, {
    Map<String, dynamic>? query,
  }) => _kirim(() => _client.get(_uri(endpoint, query), headers: _headers));

  Future<Map<String, dynamic>> post(
    String endpoint, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? query,
  }) => _kirim(
    () => _client.post(
      _uri(endpoint, query),
      headers: _headers,
      body: jsonEncode(body ?? const <String, dynamic>{}),
    ),
  );

  Future<Map<String, dynamic>> put(
    String endpoint, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? query,
  }) => _kirim(
    () => _client.put(
      _uri(endpoint, query),
      headers: _headers,
      body: jsonEncode(body ?? const <String, dynamic>{}),
    ),
  );

  Future<Map<String, dynamic>> delete(
    String endpoint, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? query,
  }) => _kirim(
    () => _client.delete(
      _uri(endpoint, query),
      headers: _headers,
      body: body == null ? null : jsonEncode(body),
    ),
  );

  /// Mengunggah satu berkas ke server.
  ///
  /// Multipart body tidak bisa dikirim lewat [http.MultipartRequest] yang
  /// sudah dibuat [_kirim], jadi request ini ditangani terpisah tapi tetap
  /// memakai error handling yang sama.
  ///
  /// [fields] dikirim sebagai field biasa, [fileField] adalah nama field
  /// berkas, dan [filePath] adalah lokasi berkas di perangkat.
  ///
  /// [filename] menggantikan nama berkas asli kalau perlu, misalnya untuk
  /// memakai ekstensi yang benar tanpa bergantung pada nama sementara
  /// hasil galeri/kamera. Berkas yang hilang atau tidak terbaca dilempar
  /// sebagai [ApiException] supaya pemanggil selalu mendapat pesan yang
  /// bisa ditampilkan ke user, bukan exception mentah.
  ///
  /// [bytes] dipakai di web, tempat `dart:io` tidak tersedia: isi berkas
  /// sudah dibaca pemanggil (mis. lewat `XFile.readAsBytes`) lalu dikirim
  /// dari sini. Selama [bytes] terisi, [filePath] tidak dibaca sama sekali.
  Future<Map<String, dynamic>> uploadFile({
    required String endpoint,
    required String fileField,
    String? filePath,
    List<int>? bytes,
    Map<String, String> fields = const <String, String>{},
    String? filename,
  }) async {
    final Uri target = endpoint.startsWith('http')
        ? Uri.parse(endpoint)
        : Uri.parse('$_baseUrl/$endpoint');

    final http.MultipartRequest request = http.MultipartRequest('POST', target)
      ..headers['Accept'] = 'application/json'
      ..fields.addAll(fields);

    if (bytes != null) {
      if (bytes.isEmpty) {
        throw const ApiException('Berkas unggahan kosong. Pilih ulang foto.');
      }

      request.files.add(
        http.MultipartFile.fromBytes(fileField, bytes, filename: filename),
      );
    } else {
      if (filePath == null || filePath.isEmpty) {
        throw const ApiException(
          'Berkas unggahan tidak ditemukan di perangkat. Pilih ulang foto.',
        );
      }

      try {
        final File file = File(filePath);
        if (!await file.exists()) {
          throw const ApiException(
            'Berkas unggahan tidak ditemukan di perangkat. Pilih ulang foto.',
          );
        }
        if (await file.length() <= 0) {
          throw const ApiException('Berkas unggahan kosong. Pilih ulang foto.');
        }

        request.files.add(
          await http.MultipartFile.fromPath(
            fileField,
            filePath,
            filename: filename,
          ),
        );
      } on ApiException {
        rethrow;
      } on FileSystemException {
        throw const ApiException(
          'Berkas unggahan tidak bisa dibaca. Pilih ulang foto.',
        );
      } on IOException {
        throw const ApiException(
          'Berkas unggahan tidak bisa dibaca. Pilih ulang foto.',
        );
      }
    }

    http.Response response;

    try {
      // Kirim lewat client milik kelas ini, BUKAN `request.send()` yang
      // memakai `HttpClient` bawaan `dart:io`. Selain supaya MockClient
      // pada pengujian ikut terpakai, cara ini juga yang membuat unggahan
      // tetap jalan di web, tempat `dart:io` tidak tersedia.
      final http.StreamedResponse streamed = await _client
          .send(request)
          .timeout(ApiConfig.timeout);
      response = await http.Response.fromStream(streamed);
    } on TimeoutException {
      throw const ApiException(
        'Server tidak merespons dalam waktu yang ditentukan. '
        'Periksa koneksi jaringan Anda.',
      );
    } on SocketException {
      throw const ApiException(
        'Tidak bisa terhubung ke server ${ApiConfig.host}. '
        'Pastikan HP dan server berada di Wi-Fi yang sama.',
      );
    } on http.ClientException catch (e) {
      throw ApiException('Gagal mengunggah berkas: ${e.message}');
    }

    return _handleError(response);
  }

  /// Menjalankan request, lalu mengubah hasilnya jadi Map JSON.
  ///
  /// Jika gagal, error-nya dilempar sebagai [ApiException].
  Future<Map<String, dynamic>> _kirim(
    Future<http.Response> Function() request,
  ) async {
    http.Response response;

    try {
      response = await request().timeout(ApiConfig.timeout);
    } on TimeoutException {
      throw const ApiException(
        'Server tidak merespons dalam waktu yang ditentukan. '
        'Periksa koneksi jaringan Anda.',
      );
    } on SocketException {
      throw const ApiException(
        'Tidak bisa terhubung ke server ${ApiConfig.host}. '
        'Pastikan HP dan server berada di Wi-Fi yang sama.',
      );
    } on http.ClientException catch (e) {
      throw ApiException('Gagal menghubungi server: ${e.message}');
    }

    return _handleError(response);
  }

  /// Mengubah [http.Response] menjadi Map JSON, atau melempar [ApiException].
  Map<String, dynamic> _handleError(http.Response response) {
    Map<String, dynamic>? json;
    String? rawError;

    if (response.body.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          json = decoded;
        }
      } on FormatException {
        // Bukan JSON (mis. pesan error PHP / HTML Apache).
        rawError = _ekstrakPesanHtml(response.body);
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (json != null) {
        return json;
      }
      throw ApiException(
        'Server membalas kosong (HTTP ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }

    // Ambil pesan dari backend bila ada, kalau tidak pakai pesan bawaan.
    final message = json?['message'];
    final String pesanFinal = message is String && message.isNotEmpty
        ? message
        : (rawError != null && rawError.isNotEmpty
            ? rawError
            : _pesanDefault(response.statusCode));

    if (kDebugMode) {
      debugPrint('[ApiClient] HTTP ${response.statusCode}: $pesanFinal');
      if (response.statusCode >= 400 && response.body.isNotEmpty) {
        debugPrint('[ApiClient] Raw body: ${response.body}');
      }
    }

    throw ApiException(
      pesanFinal,
      statusCode: response.statusCode,
    );
  }

  /// Mengekstrak pesan error sederhana jika server membalas dengan HTML.
  static String? _ekstrakPesanHtml(String body) {
    final clean = body.trim();
    if (clean.isEmpty) return null;

    // Coba cari Fatal error / Exception dari PHP
    final matchPhp = RegExp(
      r'(?:Fatal error|Parse error|Uncaught [a-zA-Z0-9_\\]+):\s*(.+?)(?:<br|\n|$)',
      caseSensitive: false,
    ).firstMatch(clean);
    if (matchPhp != null) {
      final text = matchPhp.group(1)?.replaceAll(RegExp(r'<[^>]*>'), '').trim();
      if (text != null && text.isNotEmpty) {
        return text;
      }
    }

    // Coba cari tag title atau h1 bila ada
    final matchTitle = RegExp(r'<title>(.*?)</title>', caseSensitive: false).firstMatch(clean);
    if (matchTitle != null) {
      final t = matchTitle.group(1)?.replaceAll(RegExp(r'<[^>]*>'), '').trim();
      if (t != null && t.isNotEmpty && !t.contains('404') && !t.contains('500')) {
        return t;
      }
    }

    return null;
  }

  String _pesanDefault(int statusCode) => switch (statusCode) {
    400 => 'Permintaan tidak valid.',
    401 => 'Username atau password salah.',
    403 => 'Akses ditolak.',
    404 => 'Endpoint API tidak ditemukan.',
    >= 500 => 'Server sedang bermasalah. Coba lagi nanti.',
    _ => 'Terjadi kesalahan (HTTP $statusCode).',
  };
}
