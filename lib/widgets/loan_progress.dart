import 'package:flutter/material.dart';

import '../state/loan_state.dart';
import '../utils/lingkungan.dart';

class LoanProgress extends StatefulWidget {
  const LoanProgress({super.key, required this.status});

  final LoanStatus status;

  @override
  State<LoanProgress> createState() => _LoanProgressState();
}

class _LoanProgressState extends State<LoanProgress>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final Animation<double> _scaleAnimation;
  late final Animation<double> _glowBlurAnimation;
  late final Animation<double> _glowSpreadAnimation;

  static const Color _active = Color(0xFF0B75D1);
  static const Color _inactive = Color(0xFFD3D8DE);

  // Progress tetap memakai ikon dan garis, tanpa bulatan latar.
  // Tahap Antrean dihapus dari tampilan. Setelah Pengajuan langsung
  // menuju Disetujui; status lama dari server tetap dapat diproses.
  static const List<LoanStatus> _displayStatuses = [
    LoanStatus.pengajuan,
    LoanStatus.disetujui,
    LoanStatus.dalamPerjalanan,
    LoanStatus.selesai,
  ];

  static const List<IconData> _icons = [
    Icons.description_outlined,
    Icons.check_circle_outline,
    Icons.directions_car,
    Icons.check,
  ];

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    if (!dalamWidgetTest) {
      _pulseController.repeat(reverse: true);
    } else {
      _pulseController.value = 1.0;
    }

    _scaleAnimation = Tween<double>(begin: 1.0, end: 1.12).animate(
      CurvedAnimation(
        parent: _pulseController,
        curve: Curves.easeInOut,
      ),
    );

    _glowBlurAnimation = Tween<double>(begin: 4.0, end: 12.0).animate(
      CurvedAnimation(
        parent: _pulseController,
        curve: Curves.easeInOut,
      ),
    );

    _glowSpreadAnimation = Tween<double>(begin: 1.0, end: 3.5).animate(
      CurvedAnimation(
        parent: _pulseController,
        curve: Curves.easeInOut,
      ),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Status antrean tidak memiliki langkah visual.
    final activeIndex = _displayStatuses.indexOf(
      widget.status == LoanStatus.antrean ? LoanStatus.disetujui : widget.status,
    );

    return SizedBox(
      height: 66,
      child: AnimatedBuilder(
        animation: _pulseController,
        builder: (BuildContext context, Widget? child) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: List.generate(_displayStatuses.length * 2 - 1, (index) {
              if (index.isOdd) {
                final lineIndex = index ~/ 2;
                final completed = lineIndex < activeIndex;
                return Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 400),
                    curve: Curves.easeInOut,
                    height: 2,
                    margin: const EdgeInsets.only(top: 19, left: 2, right: 2),
                    color: completed ? _active : _inactive,
                  ),
                );
              }

              final stageIndex = index ~/ 2;
              final isCompleted = stageIndex < activeIndex;
              final isActive = stageIndex == activeIndex;
              final circleColor = isCompleted || isActive ? _active : _inactive;
              // Bundaran pada status yang sudah dilewati memakai ikon centang
              final iconData = isCompleted ? Icons.check_rounded : _icons[stageIndex];

              Widget circle = Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: circleColor,
                  shape: BoxShape.circle,
                  border: isActive
                      ? Border.all(color: Colors.white, width: 2)
                      : null,
                  boxShadow: isActive
                      ? [
                          BoxShadow(
                            color: _active.withValues(alpha: 0.55),
                            blurRadius: _glowBlurAnimation.value,
                            spreadRadius: _glowSpreadAnimation.value,
                          ),
                        ]
                      : null,
                ),
                child: Center(
                  child: Icon(
                    iconData,
                    color: isCompleted || isActive
                        ? Colors.white
                        : const Color(0xFF7D8791),
                    size: 17,
                  ),
                ),
              );

              if (isActive) {
                circle = Transform.scale(
                  scale: _scaleAnimation.value,
                  child: circle,
                );
              }

              return Expanded(
                child: Column(
                  children: [
                    circle,
                    const SizedBox(height: 4),
                    Flexible(
                      child: Text(
                        _displayStatuses[stageIndex].label,
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: isCompleted || isActive
                              ? _active
                              : const Color(0xFF7D8791),
                          fontSize: 7,
                          height: 1.1,
                          fontWeight:
                              isActive ? FontWeight.w700 : FontWeight.w400,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          );
        },
      ),
    );
  }
}


