import 'package:url_launcher/url_launcher.dart';

/// Membuka WhatsApp untuk nomor [phone] yang sedang ditampilkan.
///
/// Nomor diambil dari driver di server, jadi tidak ada nomor hardcode di
/// dalam aplikasi. Nomor kosong, tidak valid, atau WhatsApp tidak terpasang
/// akan mengembalikan `false`.
Future<bool> openDriverWhatsApp(String phone) async {
  var nomor = phone.trim().replaceAll(RegExp(r'[^0-9+]'), '');
  if (nomor.isEmpty) {
    return false;
  }

  // Nomor dari database biasanya memakai format lokal 08xxxxxxxxxx.
  // WhatsApp membutuhkan format internasional tanpa tanda +.
  if (nomor.startsWith('+')) {
    nomor = nomor.substring(1);
  } else if (nomor.startsWith('0')) {
    nomor = '62${nomor.substring(1)}';
  }

  // Cegah membuka URL yang jelas bukan nomor telepon.
  if (nomor.length < 10) {
    return false;
  }

  final uri = Uri.parse('https://wa.me/$nomor');

  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}
