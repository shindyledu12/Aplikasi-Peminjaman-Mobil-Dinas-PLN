import 'package:flutter/material.dart';

import '../services/api_reference_service.dart';

/// Halaman "Pilih Jenis BBM".
///
/// Daftarnya berasal dari master `dt_bbm`, bukan daftar yang ditulis di
/// dalam aplikasi, supaya harga yang ditampilkan sama dengan harga yang
/// dipakai server saat menyimpan transaksi.
class FuelTypeSelectionPage extends StatelessWidget {
  const FuelTypeSelectionPage({
    super.key,
    required this.options,
    required this.selectedIndex,
    this.liters = 0,
  });

  /// Master jenis BBM dari `dt_bbm`.
  final List<BbmOption> options;

  /// Indeks yang sedang dipilih; -1 kalau belum ada.
  final int selectedIndex;

  /// Jumlah liter yang sudah diisi, dipakai untuk menghitung total.
  final int liters;

  String _formatPrice(int value) {
    final digits = value.toString();
    final buffer = StringBuffer();
    for (var index = 0; index < digits.length; index++) {
      if (index > 0 && (digits.length - index) % 3 == 0) {
        buffer.write('.');
      }
      buffer.write(digits[index]);
    }
    return buffer.toString();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: const Color(0xFF0B75D1),
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leading: IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back, size: 20, color: Colors.white),
          tooltip: 'Kembali',
        ),
        title: const Text(
          'Pilih Jenis BBM',
          style: TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFDCE1E6)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Pilih Jenis BBM',
                    style: TextStyle(
                      color: Color(0xFF20252B),
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (options.isEmpty)
                    const Text(
                      'Master jenis BBM belum berisi data.',
                      style: TextStyle(color: Color(0xFF65707A), fontSize: 9),
                    ),
                  for (var index = 0; index < options.length; index++) ...[
                    _FuelOption(
                      option: options[index],
                      selected: index == selectedIndex,
                      onTap: () => Navigator.of(context).pop(index),
                    ),
                    if (index != options.length - 1) const SizedBox(height: 8),
                  ],
                  if (options.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      _ringkasan(options),
                      style: const TextStyle(
                        color: Color(0xFF65707A),
                        fontSize: 8,
                        height: 1.3,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Ringkasan pilihan aktif: jumlah liter, harga per liter, dan total.
  String _ringkasan(List<BbmOption> daftar) {
    if (selectedIndex < 0 || selectedIndex >= daftar.length) {
      return 'Belum ada jenis BBM yang dipilih.';
    }

    final BbmOption pilihan = daftar[selectedIndex];

    return '${pilihan.nama}\n'
        'Jumlah/Liter: $liters L\n'
        'Harga Per Liter: Rp ${_formatPrice(pilihan.harga)}\n'
        'Total Biaya: Rp ${_formatPrice(pilihan.harga * liters)}';
  }
}

class _FuelOption extends StatelessWidget {
  const _FuelOption({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final BbmOption option;
  final bool selected;
  final VoidCallback onTap;

  String _formatPrice(int value) {
    final digits = value.toString();
    final buffer = StringBuffer();
    for (var index = 0; index < digits.length; index++) {
      if (index > 0 && (digits.length - index) % 3 == 0) {
        buffer.write('.');
      }
      buffer.write(digits[index]);
    }
    return buffer.toString();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFEAF3FF) : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? const Color(0xFF0B75D1) : const Color(0xFFDCE1E6),
          ),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.local_gas_station_outlined,
              size: 18,
              color: Color(0xFF0B75D1),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    option.nama,
                    style: const TextStyle(
                      color: Color(0xFF20252B),
                      fontSize: 9,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Rp ${_formatPrice(option.harga)} / L',
                    style: const TextStyle(
                      color: Color(0xFF77818B),
                      fontSize: 8,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              selected ? Icons.radio_button_checked : Icons.radio_button_off,
              size: 16,
              color: selected
                  ? const Color(0xFF0B75D1)
                  : const Color(0xFF7D8791),
            ),
          ],
        ),
      ),
    );
  }
}
