import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/fueling_request.dart';
import '../../state/admin_filling_state.dart';
import '../../utils/api_config.dart';
import '../../utils/constants.dart';

/// Halaman verifikasi dan persetujuan Pengajuan BBM / Energi dari Driver.
///
/// Bekerja persis seperti verifikasi transaksi BBM di Modin Web:
/// - Melihat daftar transaksi BBM dari driver
/// - Memeriksa foto indikator dan struk
/// - Menyetujui transaksi BBM
/// - Menolak transaksi BBM dengan mencantumkan alasan penolakan
class AdminFuelApprovalPage extends StatefulWidget {
  const AdminFuelApprovalPage({super.key, this.initialEnergy});

  /// Filter jenis energi: BBM atau Listrik/Daya. Null berarti menampilkan semua.
  final EnergyKind? initialEnergy;

  @override
  State<AdminFuelApprovalPage> createState() => _AdminFuelApprovalPageState();
}

class _AdminFuelApprovalPageState extends State<AdminFuelApprovalPage> {
  String _activeFilter = 'Menunggu';
  late EnergyKind? _activeEnergy = widget.initialEnergy;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        AdminFillingStateScope.maybeOf(context)?.load(paksa: true);
      }
    });
  }

  String get _pageTitle {
    if (_activeEnergy == EnergyKind.listrik) {
      return 'Pengajuan Daya Listrik';
    }
    if (_activeEnergy == EnergyKind.bbm) {
      return 'Pengajuan BBM Driver';
    }
    return 'Pengajuan BBM & Daya Driver';
  }

  List<FillingRequest> _filterRequests(List<FillingRequest> list) {
    return list.where((r) {
      if (_activeEnergy != null && r.energi != _activeEnergy) {
        return false;
      }
      if (_activeFilter == 'Menunggu') {
        return r.menunggu;
      }
      if (_activeFilter == 'Disetujui') {
        return r.disetujui || r.selesai;
      }
      if (_activeFilter == 'Ditolak') {
        return r.ditolak;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final state = AdminFillingStateScope.maybeOf(context);
    final allRequests = state?.requests ?? const <FillingRequest>[];
    final energyRequests = allRequests
        .where((r) => _activeEnergy == null || r.energi == _activeEnergy)
        .toList();
    final filtered = _filterRequests(allRequests);
    final countMenunggu = energyRequests.where((r) => r.menunggu).length;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.white,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: AppColors.textStrong,
          elevation: 0,
          scrolledUnderElevation: 0,
          toolbarHeight: 48,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, size: 20),
            onPressed: () => Navigator.of(context).maybePop(),
            tooltip: 'Kembali',
          ),
          title: Text(
            _pageTitle,
            style: const TextStyle(
              color: AppColors.textStrong,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh, size: 20),
              tooltip: 'Muat ulang',
              onPressed: () => state?.load(paksa: true),
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              // Energy tab bar
              Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Row(
                  children: [
                    _buildEnergyTab('Semua', null),
                    const SizedBox(width: 8),
                    _buildEnergyTab('BBM', EnergyKind.bbm),
                    const SizedBox(width: 8),
                    _buildEnergyTab('Daya Listrik', EnergyKind.listrik),
                  ],
                ),
              ),

              // Filter bar
              Container(
                color: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildChip('Menunggu', countMenunggu),
                      const SizedBox(width: 8),
                      _buildChip('Semua', energyRequests.length),
                      const SizedBox(width: 8),
                      _buildChip('Disetujui'),
                      const SizedBox(width: 8),
                      _buildChip('Ditolak'),
                    ],
                  ),
                ),
              ),

              const Divider(height: 1, color: AppColors.borderSoft),

              // Request list
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () async {
                    await state?.load(paksa: true);
                  },
                  child: filtered.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            SizedBox(
                              height: MediaQuery.of(context).size.height * 0.5,
                              child: _EmptyState(filter: _activeFilter),
                            ),
                          ],
                        )
                      : ListView.builder(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                          itemCount: filtered.length,
                          itemBuilder: (context, index) {
                            final request = filtered[index];
                            return _FuelRequestCard(
                              request: request,
                              isProcessing: state?.memproses == request.kdPengisian,
                              onApprove: () => _handleApprove(request),
                              onReject: () => _handleReject(request),
                            );
                          },
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildChip(String label, [int? count]) {
    final isSelected = _activeFilter == label;
    final hasBadge = count != null && count > 0;

    return InkWell(
      onTap: () {
        setState(() {
          _activeFilter = label;
        });
      },
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : const Color(0xFFF1F4F7),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? AppColors.primary : Colors.transparent,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                color: isSelected ? Colors.white : const Color(0xFF55606A),
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            if (hasBadge) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                decoration: BoxDecoration(
                  color: isSelected ? Colors.white.withValues(alpha: 0.25) : const Color(0xFFC0392B),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildEnergyTab(String label, EnergyKind? energy) {
    final isSelected = _activeEnergy == energy;
    return Expanded(
      child: InkWell(
        onTap: () {
          setState(() {
            _activeEnergy = energy;
          });
        },
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected
                ? (energy == EnergyKind.listrik
                    ? const Color(0xFFD4A017)
                    : (energy == EnergyKind.bbm
                        ? const Color(0xFF0B75D1)
                        : AppColors.primary))
                : const Color(0xFFF1F4F7),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: isSelected ? Colors.white : const Color(0xFF55606A),
              fontSize: 10.5,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _handleApprove(FillingRequest request) async {
    final isListrik = request.energi == EnergyKind.listrik;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isListrik ? 'Setujui Pengajuan Daya?' : 'Setujui Pengajuan BBM?'),
        content: Text(
          isListrik
              ? 'Setujui pengisian daya untuk kendaraan ${request.namaKendaraan} (${request.plat}) '
                  'dengan estimasi ${request.kwh != null ? "${request.kwh} kWh" : "Rp ${_formatRupiah(request.rupiah)}"}?'
              : 'Setujui pengisian BBM untuk kendaraan ${request.namaKendaraan} (${request.plat}) '
                  'dengan estimasi biaya Rp ${_formatRupiah(request.rupiah)}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2E7D32)),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Setujui', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    final state = AdminFillingStateScope.maybeOf(context);
    final error = await state?.approve(request.kdPengisian);

    if (!mounted) return;
    if (error == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isListrik
              ? 'Pengajuan daya listrik berhasil disetujui.'
              : 'Pengajuan BBM berhasil disetujui.'),
          backgroundColor: const Color(0xFF2E7D32),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal: $error'), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _handleReject(FillingRequest request) async {
    final isListrik = request.energi == EnergyKind.listrik;
    final controller = TextEditingController();
    final confirm = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isListrik ? 'Tolak Pengajuan Daya' : 'Tolak Pengajuan BBM'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Masukkan alasan penolakan untuk driver:',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: controller,
              maxLines: 3,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Contoh: Bukti foto indikator tidak jelas / nominal tidak sesuai',
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.all(10),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(null),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFC0392B)),
            onPressed: () {
              final text = controller.text.trim();
              if (text.isEmpty) {
                return;
              }
              Navigator.of(ctx).pop(text);
            },
            child: const Text('Tolak', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == null || confirm.isEmpty || !mounted) return;

    final state = AdminFillingStateScope.maybeOf(context);
    final error = await state?.reject(request.kdPengisian, confirm);

    if (!mounted) return;
    if (error == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isListrik
              ? 'Pengajuan daya listrik telah ditolak.'
              : 'Pengajuan BBM telah ditolak.'),
          backgroundColor: const Color(0xFFC0392B),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal: $error'), backgroundColor: Colors.red),
      );
    }
  }

  static String _formatRupiah(num? nominal) {
    if (nominal == null || nominal == 0) return '0';
    final n = nominal.toInt().toString();
    final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    return n.replaceAllMapped(reg, (Match m) => '${m[1]}.');
  }
}

class _FuelRequestCard extends StatelessWidget {
  const _FuelRequestCard({
    required this.request,
    required this.isProcessing,
    required this.onApprove,
    required this.onReject,
  });

  final FillingRequest request;
  final bool isProcessing;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final isBbm = request.isBbm;
    final statusColor = _statusColor(request.status);
    final statusLabel = request.status.label;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderSoft),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Jenis energi + Kode + Status
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: (isBbm ? const Color(0xFF0B75D1) : const Color(0xFFD4A017))
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isBbm ? Icons.local_gas_station : Icons.bolt,
                      size: 13,
                      color: isBbm ? const Color(0xFF0B75D1) : const Color(0xFFD4A017),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      isBbm ? 'BBM' : 'Listrik',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: isBbm ? const Color(0xFF0B75D1) : const Color(0xFFD4A017),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                request.kdPengisian,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF77818B),
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),

          // Info Kendaraan & Peminjam
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${request.namaKendaraan ?? "-"} (${request.plat ?? "-"})',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF20252B),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Driver: ${(request.namaDriver ?? "").isNotEmpty ? request.namaDriver! : "-"} • Peminjam: ${(request.namaPeminjam ?? "").isNotEmpty ? request.namaPeminjam! : "-"}',
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: Color(0xFF616D78),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Peminjaman: ${request.kdPeminjaman} • ${request.tanggal}',
                      style: const TextStyle(
                        fontSize: 9.5,
                        color: Color(0xFF8C98A4),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),

          // Detail Pengisian Box
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF8F9FA),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFE9ECEF)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isBbm ? 'Jumlah Liter' : 'Daya Listrik',
                        style: const TextStyle(fontSize: 8.5, color: Color(0xFF77818B)),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        isBbm ? '${request.liter ?? 0} Liter' : '${request.kwh ?? 0} kWh',
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
                Container(width: 1, height: 28, color: const Color(0xFFDEE2E6)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Total Biaya',
                        style: TextStyle(fontSize: 8.5, color: Color(0xFF77818B)),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        'Rp ${_formatRupiah(request.rupiah)}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF0B75D1),
                        ),
                      ),
                    ],
                  ),
                ),
                if (request.km != null && request.km! > 0) ...[
                  Container(width: 1, height: 28, color: const Color(0xFFDEE2E6)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'KM',
                          style: TextStyle(fontSize: 8.5, color: Color(0xFF77818B)),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          '${request.km} KM',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),

          // Catatan driver bila ada
          if (request.catatan.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Catatan: ${request.catatan}',
              style: const TextStyle(
                fontSize: 10,
                fontStyle: FontStyle.italic,
                color: Color(0xFF616D78),
              ),
            ),
          ],

          // Alasan penolakan bila ditolak
          if (request.ditolak && (request.catatanAdmin ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFFFEBEE),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFFFCDD2)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline, size: 14, color: Color(0xFFC62828)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Alasan penolakan: ${request.catatanAdmin ?? "-"}',
                      style: const TextStyle(
                        fontSize: 10,
                        color: Color(0xFFC62828),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Bukti Foto Indikator & Foto Struk
          const SizedBox(height: 10),
          Row(
            children: [
              _buildPhotoThumbnail(
                context,
                'Foto Indikator',
                request.fotoIndikator ?? '',
                subtitleIfEmpty: 'Indikator (Belum ada)',
              ),
              const SizedBox(width: 10),
              _buildPhotoThumbnail(
                context,
                'Foto Struk / Odometer',
                (request.fotoStruk ?? '').isNotEmpty ? request.fotoStruk! : (request.foto ?? ''),
                subtitleIfEmpty: request.menunggu
                    ? 'Struk (Setelah Perjalanan)'
                    : 'Struk (Belum ada)',
              ),
            ],
          ),

          // Tombol Aksi Verifikasi jika masih Menunggu
          if (request.menunggu) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: isProcessing ? null : onReject,
                    icon: const Icon(Icons.close, size: 14, color: Color(0xFFC0392B)),
                    label: const Text(
                      'Tolak',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFC0392B),
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Color(0xFFC0392B)),
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: isProcessing ? null : onApprove,
                    icon: const Icon(Icons.check, size: 14, color: Colors.white),
                    label: const Text(
                      'Setujui',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2E7D32),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPhotoThumbnail(
    BuildContext context,
    String label,
    String? photoUrl, {
    String? subtitleIfEmpty,
  }) {
    final url = ApiConfig.urlFotoUpload(photoUrl ?? '');
    final hasPhoto = url.isNotEmpty;

    return Expanded(
      child: InkWell(
        onTap: hasPhoto
            ? () {
                showDialog<void>(
                  context: context,
                  builder: (ctx) => Dialog(
                    backgroundColor: Colors.transparent,
                    insetPadding: const EdgeInsets.all(16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.close, color: Colors.white, size: 28),
                              onPressed: () => Navigator.of(ctx).pop(),
                            ),
                          ],
                        ),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.network(
                            url,
                            fit: BoxFit.contain,
                            loadingBuilder: (context, child, loadingProgress) {
                              if (loadingProgress == null) return child;
                              return Container(
                                color: Colors.white,
                                padding: const EdgeInsets.all(32),
                                child: const Center(
                                  child: CircularProgressIndicator(),
                                ),
                              );
                            },
                            errorBuilder: (context, error, stackTrace) => Container(
                              color: Colors.white,
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.broken_image, size: 48, color: Colors.grey),
                                  const SizedBox(height: 8),
                                  const Text(
                                    'Foto gagal dimuat dari server',
                                    style: TextStyle(fontWeight: FontWeight.w600),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    url,
                                    style: const TextStyle(fontSize: 10, color: Colors.grey),
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }
            : null,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: hasPhoto ? const Color(0xFFF0F7FF) : const Color(0xFFF5F5F5),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: hasPhoto ? const Color(0xFFCCE4FF) : const Color(0xFFE0E0E0),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                hasPhoto ? Icons.image : Icons.image_not_supported_outlined,
                size: 14,
                color: hasPhoto ? const Color(0xFF0B75D1) : const Color(0xFF9E9E9E),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  hasPhoto ? label : (subtitleIfEmpty ?? '$label (Kosong)'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                    color: hasPhoto ? const Color(0xFF0B75D1) : const Color(0xFF9E9E9E),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Color _statusColor(FillingRequestStatus status) => switch (status) {
    FillingRequestStatus.menunggu => const Color(0xFFB26A00),
    FillingRequestStatus.disetujui => const Color(0xFF2E7D32),
    FillingRequestStatus.ditolak => const Color(0xFFC0392B),
    FillingRequestStatus.selesai => const Color(0xFF2E7D32),
  };

  static String _formatRupiah(num? nominal) {
    if (nominal == null || nominal == 0) return '0';
    final n = nominal.toInt().toString();
    final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    return n.replaceAllMapped(reg, (Match m) => '${m[1]}.');
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.filter});

  final String filter;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                color: Color(0xFFFFF3E0),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.local_gas_station_rounded,
                size: 32,
                color: Color(0xFFE65100),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Tidak ada pengajuan ($filter)',
              style: const TextStyle(
                color: Color(0xFF20252B),
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Pengajuan pengisian BBM dari driver akan tampil di sini untuk diverifikasi.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xFF77818B),
                fontSize: 11,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
