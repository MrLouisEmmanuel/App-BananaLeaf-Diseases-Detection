import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/disease_info.dart';

/// Visualisasi pola gejala daun pisang secara vektor presisi (100% offline).
///
/// Jika `disease.imageAsset` tersedia di masa depan, foto asli otomatis ditampilkan;
/// jika belum ada, ilustrasi pola gejala diagnostik (urat daun, bentuk bercak,
/// halo kuning, tepi kering, atau jantung menghitam) tetap membantu petani
/// mencocokkan kondisi daun secara visual di kebun.
class DiseaseVisualIllustration extends StatelessWidget {
  final DiseaseInfo disease;
  final double? width;
  final double? height;
  final BorderRadius borderRadius;
  final bool showCaptionBadge;

  const DiseaseVisualIllustration({
    super.key,
    required this.disease,
    this.width,
    this.height,
    this.borderRadius = const BorderRadius.all(Radius.circular(14)),
    this.showCaptionBadge = false,
  });

  @override
  Widget build(BuildContext context) {
    final asset = disease.imageAsset;
    return ClipRRect(
      borderRadius: borderRadius,
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (asset != null && asset.isNotEmpty)
              Image.asset(
                asset,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _VectorSymptomCanvas(
                  diseaseId: disease.id,
                ),
              )
            else
              _VectorSymptomCanvas(diseaseId: disease.id),
            if (showCaptionBadge)
              Positioned(
                left: 10,
                right: 10,
                bottom: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.visibility_rounded,
                        color: Colors.white,
                        size: 15,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Ciri visual: ${disease.visualCueCaption}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            height: 1.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _VectorSymptomCanvas extends StatelessWidget {
  final String diseaseId;
  const _VectorSymptomCanvas({required this.diseaseId});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _BananaLeafSymptomPainter(diseaseId: diseaseId),
    );
  }
}

class _BananaLeafSymptomPainter extends CustomPainter {
  final String diseaseId;
  _BananaLeafSymptomPainter({required this.diseaseId});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 1. Latar kebun lembut
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF143523), Color(0xFF214E34)],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), bgPaint);

    // 2. Bentuk helai daun pisang memanjang miring dengan tulang tengah (midrib)
    canvas.save();
    final leafPath = Path()
      ..moveTo(-w * 0.08, h * 0.85)
      ..quadraticBezierTo(w * 0.12, h * 0.08, w * 0.96, h * 0.04)
      ..quadraticBezierTo(w * 1.04, h * 0.52, w * 0.78, h * 0.96)
      ..quadraticBezierTo(w * 0.32, h * 1.08, -w * 0.08, h * 0.85)
      ..close();

    final leafBaseColors = switch (diseaseId) {
      'panama_fusarium' => [const Color(0xFF7CB342), const Color(0xFF558B2F)],
      'blood_moko_disease' => [const Color(0xFF9E9D24), const Color(0xFF689F38)],
      'healthy_leaf' => [const Color(0xFF38A169), const Color(0xFF1E7E4A)],
      _ => [const Color(0xFF4CAF50), const Color(0xFF2E7D32)],
    };

    final leafPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: leafBaseColors,
      ).createShader(Rect.fromLTWH(0, 0, w, h));

    canvas.drawPath(leafPath, leafPaint);
    canvas.clipPath(leafPath);

    // 3. Urat daun paralel khas daun pisang
    final veinPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.14)
      ..strokeWidth = math.max(1.0, w * 0.008)
      ..style = PaintingStyle.stroke;

    for (int i = -6; i <= 14; i++) {
      final startX = i * (w * 0.1);
      canvas.drawLine(
        Offset(startX, -h * 0.1),
        Offset(startX + w * 0.28, h * 1.1),
        veinPaint,
      );
    }

    // Tulang daun tengah (midrib)
    final midribPaint = Paint()
      ..color = const Color(0xFFC5E1A5).withValues(alpha: 0.55)
      ..strokeWidth = math.max(2.2, w * 0.032)
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(-w * 0.05, h * 0.82),
      Offset(w * 0.98, h * 0.14),
      midribPaint,
    );

    // 4. Pola gejala spesifik per penyakit
    switch (diseaseId) {
      case 'black_sigatoka':
        _paintBlackSigatoka(canvas, w, h);
        break;
      case 'yellow_sigatoka':
        _paintYellowSigatoka(canvas, w, h);
        break;
      case 'cordana_leaf_spot':
        _paintCordana(canvas, w, h);
        break;
      case 'panama_fusarium':
        _paintPanamaFusarium(canvas, w, h);
        break;
      case 'blood_moko_disease':
        _paintBloodMoko(canvas, w, h);
        break;
      case 'pestalotiopsis':
        _paintPestalotiopsis(canvas, w, h);
        break;
      case 'healthy_leaf':
      default:
        _paintHealthySheen(canvas, w, h);
        break;
    }

    canvas.restore();
  }

  void _paintBlackSigatoka(Canvas canvas, double w, double h) {
    // Tepi kuning pucat di sekitar garis-garis cokelat tua/hitam sejajar urat
    final yellowHalo = Paint()
      ..color = const Color(0xFFFACC15).withValues(alpha: 0.75)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    final darkStreak = Paint()
      ..color = const Color(0xFF2B140C)
      ..strokeCap = StrokeCap.round;

    final spots = [
      (0.24, 0.34, 0.16, 0.032),
      (0.36, 0.28, 0.22, 0.042),
      (0.52, 0.42, 0.26, 0.05),
      (0.66, 0.54, 0.20, 0.045),
      (0.42, 0.64, 0.22, 0.042),
      (0.22, 0.58, 0.14, 0.03),
      (0.74, 0.28, 0.15, 0.035),
    ];

    for (final (cx, cy, len, thick) in spots) {
      final p1 = Offset(w * cx, h * cy);
      final p2 = Offset(w * (cx + len * 0.45), h * (cy + len * 0.92));
      yellowHalo.strokeWidth = math.max(5, w * thick * 1.9);
      darkStreak.strokeWidth = math.max(3, w * thick);
      canvas.drawLine(p1, p2, yellowHalo);
      canvas.drawLine(p1, p2, darkStreak);
    }

    // Area nekrosis menyatu
    final coalesced = Paint()..color = const Color(0xFF1F110B).withValues(alpha: 0.9);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.58, h * 0.52),
        width: w * 0.22,
        height: h * 0.16,
      ),
      coalesced,
    );
  }

  void _paintYellowSigatoka(Canvas canvas, double w, double h) {
    final haloPaint = Paint()..color = const Color(0xFFFDE047);
    final brownPaint = Paint()..color = const Color(0xFF78350F);
    final greyCenter = Paint()..color = const Color(0xFFD6D3D1);

    final spots = [
      (0.26, 0.36, 0.16, 0.09, 0.9),
      (0.52, 0.28, 0.20, 0.11, 0.95),
      (0.68, 0.52, 0.19, 0.10, 0.9),
      (0.38, 0.66, 0.22, 0.11, 0.95),
      (0.76, 0.24, 0.14, 0.08, 0.85),
    ];

    for (final (cx, cy, rw, rh, angle) in spots) {
      canvas.save();
      canvas.translate(w * cx, h * cy);
      canvas.rotate(angle);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: w * rw * 1.45, height: h * rh * 1.55),
        haloPaint,
      );
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: w * rw, height: h * rh),
        brownPaint,
      );
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: w * rw * 0.45, height: h * rh * 0.45),
        greyCenter,
      );
      canvas.restore();
    }
  }

  void _paintCordana(Canvas canvas, double w, double h) {
    // Bercak mata/oval besar konsentris dari tepi daun dengan pita kuning tebal
    final centers = [
      (0.74, 0.66, 0.40, 0.26, -0.35),
      (0.30, 0.24, 0.32, 0.22, -0.4),
    ];

    for (final (cx, cy, rw, rh, angle) in centers) {
      canvas.save();
      canvas.translate(w * cx, h * cy);
      canvas.rotate(angle);

      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: w * rw * 1.28, height: h * rh * 1.32),
        Paint()..color = const Color(0xFFFACC15),
      );
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: w * rw, height: h * rh),
        Paint()..color = const Color(0xFF9A5B25),
      );
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: w * rw * 0.72, height: h * rh * 0.72),
        Paint()..color = const Color(0xFFC08A53),
      );
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: w * rw * 0.44, height: h * rh * 0.44),
        Paint()
          ..color = const Color(0xFF7C3F14)
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.5, w * 0.015),
      );
      canvas.restore();
    }
  }

  void _paintPanamaFusarium(Canvas canvas, double w, double h) {
    // Menguning kuat dari seluruh tepi luar menuju tulang daun tengah
    final marginYellow = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0.0, 0.0),
        radius: 0.78,
        colors: [
          Colors.transparent,
          const Color(0xFFFACC15).withValues(alpha: 0.72),
          const Color(0xFFEAB308),
          const Color(0xFF92400E),
        ],
        stops: const [0.35, 0.68, 0.86, 1.0],
      ).createShader(Rect.fromLTWH(0, 0, w, h));

    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), marginYellow);

    // Lipatan/patah layu di pangkal
    final wiltLine = Paint()
      ..color = const Color(0xFF78350F).withValues(alpha: 0.7)
      ..strokeWidth = math.max(2, w * 0.025)
      ..style = PaintingStyle.stroke;
    canvas.drawArc(
      Rect.fromLTWH(w * 0.1, h * 0.45, w * 0.55, h * 0.4),
      0.3,
      1.7,
      false,
      wiltLine,
    );
  }

  void _paintBloodMoko(Canvas canvas, double w, double h) {
    // Area kuning layu acak di helai daun
    final patchYellow = Paint()
      ..color = const Color(0xFFFDE047).withValues(alpha: 0.75)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    canvas.drawCircle(Offset(w * 0.30, h * 0.42), w * 0.24, patchYellow);
    canvas.drawCircle(Offset(w * 0.56, h * 0.26), w * 0.20, patchYellow);

    // Ilustrasi jantung pisang menghitam & kering di pojok kanan bawah
    final budRect = Rect.fromCenter(
      center: Offset(w * 0.74, h * 0.68),
      width: w * 0.26,
      height: h * 0.38,
    );
    canvas.drawOval(budRect, Paint()..color = const Color(0xFF291717));
    canvas.drawOval(
      budRect.deflate(w * 0.04),
      Paint()
        ..color = const Color(0xFF7F1D1D)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.5, w * 0.018),
    );
    // Tetes lendir kemerahan di ujung
    canvas.drawCircle(
      Offset(w * 0.74, h * 0.88),
      math.max(2.5, w * 0.032),
      Paint()..color = const Color(0xFFDC2626),
    );
  }

  void _paintPestalotiopsis(Canvas canvas, double w, double h) {
    // Tepi dan ujung daun mengering abu-abu pucat dengan garis tepi cokelat tua + titik hitam
    final dryEdge = Path()
      ..moveTo(w * 0.52, 0)
      ..quadraticBezierTo(w * 0.66, h * 0.26, w * 0.58, h * 0.46)
      ..quadraticBezierTo(w * 0.72, h * 0.62, w * 0.62, h * 0.98)
      ..lineTo(w * 1.1, h * 1.1)
      ..lineTo(w * 1.1, -h * 0.1)
      ..close();

    canvas.drawPath(
      dryEdge,
      Paint()
        ..color = const Color(0xFF5D4037)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(4, w * 0.048),
    );
    canvas.drawPath(dryEdge, Paint()..color = const Color(0xFFD6D3D1));

    // Titik-titik hitam kecil (acervuli jamur)
    final speckPaint = Paint()..color = const Color(0xFF27272A);
    final specks = [
      (0.72, 0.26),
      (0.80, 0.34),
      (0.76, 0.48),
      (0.84, 0.58),
      (0.74, 0.70),
      (0.82, 0.78),
    ];
    for (final (sx, sy) in specks) {
      canvas.drawCircle(
        Offset(w * sx, h * sy),
        math.max(1.4, w * 0.016),
        speckPaint,
      );
    }
  }

  void _paintHealthySheen(Canvas canvas, double w, double h) {
    // Kilau matahari segar merata di permukaan daun sehat
    final sheen = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: 0.22),
          Colors.transparent,
          const Color(0xFFA7F3D0).withValues(alpha: 0.16),
        ],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), sheen);
  }

  @override
  bool shouldRepaint(covariant _BananaLeafSymptomPainter oldDelegate) =>
      oldDelegate.diseaseId != diseaseId;
}
