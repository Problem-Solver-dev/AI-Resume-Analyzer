import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:frontend/theme/app_theme.dart';

class AreaSeries {
  const AreaSeries({
    required this.name,
    required this.values,
    required this.color,
    this.showDots = false,
  });

  final String name;
  final List<double> values;
  final Color color;
  final bool showDots;
}

class SmoothAreaLineChart extends StatelessWidget {
  const SmoothAreaLineChart({
    super.key,
    required this.labels,
    required this.series,
    this.maxY,
    this.height = 220,
    this.emptyText = 'No data yet',
  });

  final List<String> labels;
  final List<AreaSeries> series;
  final double? maxY;
  final double height;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    final hasPoints =
        labels.isNotEmpty && series.isNotEmpty && series.any((s) => s.values.isNotEmpty);

    if (!hasPoints) {
      return SizedBox(
        height: height,
        child: Center(
          child: Text(
            emptyText,
            style: TextStyle(color: tokens.textSecondary),
          ),
        ),
      );
    }

    double computedMax = maxY ?? 0;
    if (maxY == null) {
      for (final s in series) {
        for (final v in s.values) {
          if (v > computedMax) computedMax = v;
        }
      }
      computedMax = computedMax <= 0 ? 4 : (computedMax * 1.25).ceilToDouble();
    }

    return SizedBox(
      height: height,
      child: CustomPaint(
        size: Size.infinite,
        painter: _SmoothAreaPainter(
          labels: labels,
          series: series,
          maxY: computedMax,
          gridColor: tokens.border,
          labelColor: tokens.textSecondary,
        ),
      ),
    );
  }
}

class _SmoothAreaPainter extends CustomPainter {
  _SmoothAreaPainter({
    required this.labels,
    required this.series,
    required this.maxY,
    required this.gridColor,
    required this.labelColor,
  });

  final List<String> labels;
  final List<AreaSeries> series;
  final double maxY;
  final Color gridColor;
  final Color labelColor;

  void _drawDashedLine(Canvas canvas, Offset a, Offset b, Paint paint) {
    const dash = 4.0;
    const gap = 4.0;
    final dx = b.dx - a.dx;
    final dy = b.dy - a.dy;
    final dist = math.sqrt(dx * dx + dy * dy);
    if (dist == 0) return;
    final steps = (dist / (dash + gap)).floor();
    for (int i = 0; i <= steps; i++) {
      final t1 = (i * (dash + gap)) / dist;
      final t2 = math.min(1.0, (i * (dash + gap) + dash) / dist);
      canvas.drawLine(
        Offset(a.dx + dx * t1, a.dy + dy * t1),
        Offset(a.dx + dx * t2, a.dy + dy * t2),
        paint,
      );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 36.0;
    const rightPad = 14.0;
    const topPad = 12.0;
    const bottomPad = 28.0;

    final chartW = math.max(10.0, size.width - leftPad - rightPad);
    final chartH = math.max(10.0, size.height - topPad - bottomPad);

    final gridPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.75)
      ..strokeWidth = 1;

    const yTicks = 4;
    for (int i = 0; i <= yTicks; i++) {
      final ratio = i / yTicks;
      final y = topPad + chartH - (ratio * chartH);
      _drawDashedLine(
        canvas,
        Offset(leftPad, y),
        Offset(leftPad + chartW, y),
        gridPaint,
      );

      final val = maxY * ratio;
      final text = val == val.roundToDouble()
          ? val.toInt().toString()
          : val.toStringAsFixed(1);
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(color: labelColor, fontSize: 10.5),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(leftPad - tp.width - 8, y - tp.height / 2));
    }

    final n = labels.length;
    double xAt(int i) => n <= 1 ? leftPad + chartW / 2 : leftPad + (i / (n - 1)) * chartW;
    double yAt(double v) => topPad + chartH - (v.clamp(0, maxY) / maxY) * chartH;

    final maxLabelCount = (chartW / 60).floor().clamp(2, 8);
    final step = math.max(1, (n / maxLabelCount).ceil());
    for (int i = 0; i < n; i++) {
      if (i % step != 0 && i != n - 1) continue;
      final tp = TextPainter(
        text: TextSpan(
          text: labels[i],
          style: TextStyle(color: labelColor, fontSize: 10.5),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final x = (xAt(i) - tp.width / 2).clamp(0.0, size.width - tp.width);
      tp.paint(canvas, Offset(x, topPad + chartH + 8));
    }

    for (final s in series) {
      if (s.values.isEmpty) continue;
      final pts = <Offset>[
        for (int i = 0; i < math.min(n, s.values.length); i++)
          Offset(xAt(i), yAt(s.values[i])),
      ];

      final linePath = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (int i = 0; i < pts.length - 1; i++) {
        final p0 = pts[i];
        final p1 = pts[i + 1];
        final cx = (p0.dx + p1.dx) / 2;
        linePath.cubicTo(cx, p0.dy, cx, p1.dy, p1.dx, p1.dy);
      }

      if (pts.length > 1) {
        final areaPath = Path.from(linePath)
          ..lineTo(pts.last.dx, topPad + chartH)
          ..lineTo(pts.first.dx, topPad + chartH)
          ..close();

        final fillPaint = Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              s.color.withValues(alpha: 0.28),
              s.color.withValues(alpha: 0.02),
            ],
          ).createShader(Rect.fromLTWH(leftPad, topPad, chartW, chartH));
        canvas.drawPath(areaPath, fillPaint);
      }

      final strokePaint = Paint()
        ..color = s.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(linePath, strokePaint);

      if (s.showDots || pts.length <= 2) {
        final dotFill = Paint()..color = s.color;
        final dotRing = Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5;
        for (final pt in pts) {
          canvas.drawCircle(pt, 4, dotFill);
          canvas.drawCircle(pt, 4, dotRing);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SmoothAreaPainter oldDelegate) => true;
}

class DonutDatum {
  const DonutDatum({required this.label, required this.value});
  final String label;
  final int value;
}

class DonutChart extends StatelessWidget {
  const DonutChart({
    super.key,
    required this.data,
    this.size = 156,
    this.emptyText = 'No skills detected yet',
  });

  final List<DonutDatum> data;
  final double size;
  final String emptyText;

  static const List<Color> _palette = [
    Color(0xFF3B82F6),
    Color(0xFF14B8A6),
    Color(0xFF6366F1),
    Color(0xFFF59E0B),
    Color(0xFFF43F5E),
    Color(0xFF06B6D4),
  ];

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    final total = data.fold<int>(0, (sum, e) => sum + e.value);
    if (data.isEmpty || total <= 0) {
      return SizedBox(
        height: 200,
        child: Center(
          child: Text(emptyText, style: TextStyle(color: tokens.textSecondary)),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
            painter: _DonutPainter(
              data: data,
              total: total,
              palette: _palette,
              dividerColor: tokens.card,
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$total',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: tokens.textPrimary,
                    ),
                  ),
                  Text(
                    'Total',
                    style: TextStyle(
                      fontSize: 11,
                      color: tokens.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 14,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            for (int i = 0; i < data.length; i++)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: _palette[i % _palette.length],
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${data[i].label} (${data[i].value})',
                    style: TextStyle(
                      fontSize: 12,
                      color: tokens.textSecondary,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter({
    required this.data,
    required this.total,
    required this.palette,
    required this.dividerColor,
  });

  final List<DonutDatum> data;
  final int total;
  final List<Color> palette;
  final Color dividerColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 12;
    const strokeW = 24.0;
    final rect = Rect.fromCircle(center: center, radius: radius);

    double startAngle = -math.pi / 2;
    for (int i = 0; i < data.length; i++) {
      final sweep = (data[i].value / total) * math.pi * 2;
      final paint = Paint()
        ..color = palette[i % palette.length]
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeW;
      canvas.drawArc(rect, startAngle, sweep, false, paint);

      if (data.length > 1) {
        final gapPaint = Paint()
          ..color = dividerColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeW + 2;
        canvas.drawArc(rect, startAngle, 0.035, false, gapPaint);
      }
      startAngle += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) => true;
}

class BarDatum {
  const BarDatum({required this.label, required this.value});
  final String label;
  final int value;
}

class GradientBarChart extends StatelessWidget {
  const GradientBarChart({
    super.key,
    required this.data,
    this.height = 190,
  });

  final List<BarDatum> data;
  final double height;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    return SizedBox(
      height: height,
      child: CustomPaint(
        size: Size.infinite,
        painter: _GradientBarPainter(
          data: data,
          primary: tokens.accentPrimary,
          secondary: tokens.accentSecondary,
          gridColor: tokens.border,
          labelColor: tokens.textSecondary,
          valueColor: tokens.textPrimary,
        ),
      ),
    );
  }
}

class _GradientBarPainter extends CustomPainter {
  _GradientBarPainter({
    required this.data,
    required this.primary,
    required this.secondary,
    required this.gridColor,
    required this.labelColor,
    required this.valueColor,
  });

  final List<BarDatum> data;
  final Color primary;
  final Color secondary;
  final Color gridColor;
  final Color labelColor;
  final Color valueColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (data.isEmpty) return;
    const leftPad = 34.0;
    const rightPad = 14.0;
    const topPad = 18.0;
    const bottomPad = 28.0;
    final chartW = math.max(10.0, size.width - leftPad - rightPad);
    final chartH = math.max(10.0, size.height - topPad - bottomPad);

    final maxVal = math.max(
      2,
      data.fold<int>(0, (m, d) => d.value > m ? d.value : m),
    );

    final gridPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.7)
      ..strokeWidth = 1;
    for (int i = 0; i <= 4; i++) {
      final y = topPad + chartH - (i / 4) * chartH;
      canvas.drawLine(Offset(leftPad, y), Offset(leftPad + chartW, y), gridPaint);
      final labelVal = (maxVal * i / 4);
      final text = labelVal == labelVal.roundToDouble()
          ? labelVal.toInt().toString()
          : labelVal.toStringAsFixed(1);
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(color: labelColor, fontSize: 10.5),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(leftPad - tp.width - 8, y - tp.height / 2));
    }

    final slotW = chartW / data.length;
    final barW = math.min(110.0, slotW * 0.56);

    for (int i = 0; i < data.length; i++) {
      final d = data[i];
      final cx = leftPad + slotW * i + slotW / 2;
      final barH = (d.value / maxVal) * chartH;
      final rect = RRect.fromRectAndCorners(
        Rect.fromLTWH(cx - barW / 2, topPad + chartH - barH, barW, barH),
        topLeft: const Radius.circular(8),
        topRight: const Radius.circular(8),
      );
      if (barH > 0) {
        final paint = Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [primary, secondary],
          ).createShader(rect.outerRect);
        canvas.drawRRect(rect, paint);

        final vtp = TextPainter(
          text: TextSpan(
            text: '${d.value}',
            style: TextStyle(
              color: valueColor,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        vtp.paint(canvas, Offset(cx - vtp.width / 2, rect.top - vtp.height - 4));
      }

      final ltp = TextPainter(
        text: TextSpan(
          text: d.label,
          style: TextStyle(color: labelColor, fontSize: 11),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      ltp.paint(canvas, Offset(cx - ltp.width / 2, topPad + chartH + 8));
    }
  }

  @override
  bool shouldRepaint(covariant _GradientBarPainter oldDelegate) => true;
}

class HorizontalSkillBarChart extends StatelessWidget {
  const HorizontalSkillBarChart({
    super.key,
    required this.data,
    this.emptyText = 'No skill demand data yet',
  });

  final List<BarDatum> data;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    if (data.isEmpty) {
      return SizedBox(
        height: 180,
        child: Center(
          child: Text(emptyText, style: TextStyle(color: tokens.textSecondary)),
        ),
      );
    }
    final maxVal = math.max(
      1,
      data.fold<int>(0, (m, d) => d.value > m ? d.value : m),
    );
    return Column(
      children: [
        for (final item in data)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                SizedBox(
                  width: 110,
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: tokens.textSecondary),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final w = (item.value / maxVal) * constraints.maxWidth;
                      return Stack(
                        children: [
                          Container(
                            height: 14,
                            decoration: BoxDecoration(
                              color: tokens.border.withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(7),
                            ),
                          ),
                          Container(
                            width: math.max(8, w),
                            height: 14,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [tokens.accentPrimary, tokens.accentSecondary],
                              ),
                              borderRadius: BorderRadius.circular(7),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 26,
                  child: Text(
                    '${item.value}',
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class RadarAxisDatum {
  const RadarAxisDatum({
    required this.axis,
    required this.current,
    required this.benchmark,
  });

  final String axis;
  final double current;
  final double benchmark;
}

class PerformanceRadarChart extends StatelessWidget {
  const PerformanceRadarChart({
    super.key,
    required this.axes,
    this.size = 280,
  });

  final List<RadarAxisDatum> axes;
  final double size;

  @override
  Widget build(BuildContext context) {
    final tokens = AppColorTokens.of(context);
    if (axes.length < 3) {
      return const SizedBox.shrink();
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
            painter: _RadarPainter(
              axes: axes,
              primary: tokens.accentPrimary,
              secondary: tokens.accentSecondary,
              gridColor: tokens.border,
              labelColor: tokens.textSecondary,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 20,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            _legendItem(tokens.accentPrimary, 'Current Performance', tokens.textSecondary),
            _legendItem(tokens.accentSecondary, 'Industry Benchmark', tokens.textSecondary),
          ],
        ),
      ],
    );
  }

  Widget _legendItem(Color color, String label, Color textColor) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(fontSize: 12, color: textColor)),
      ],
    );
  }
}

class _RadarPainter extends CustomPainter {
  _RadarPainter({
    required this.axes,
    required this.primary,
    required this.secondary,
    required this.gridColor,
    required this.labelColor,
  });

  final List<RadarAxisDatum> axes;
  final Color primary;
  final Color secondary;
  final Color gridColor;
  final Color labelColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 46;
    final count = axes.length;

    Offset pointAt(int index, double fraction) {
      final angle = -math.pi / 2 + (index * 2 * math.pi / count);
      return Offset(
        center.dx + math.cos(angle) * radius * fraction,
        center.dy + math.sin(angle) * radius * fraction,
      );
    }

    final webPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    for (final ring in [0.25, 0.5, 0.75, 1.0]) {
      final path = Path();
      for (int i = 0; i < count; i++) {
        final p = pointAt(i, ring);
        if (i == 0) {
          path.moveTo(p.dx, p.dy);
        } else {
          path.lineTo(p.dx, p.dy);
        }
      }
      path.close();
      canvas.drawPath(path, webPaint);
    }

    for (int i = 0; i < count; i++) {
      final outer = pointAt(i, 1.0);
      canvas.drawLine(center, outer, webPaint);

      final labelPos = pointAt(i, 1.24);
      final tp = TextPainter(
        text: TextSpan(
          text: axes[i].axis,
          style: TextStyle(color: labelColor, fontSize: 10.5),
        ),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      )..layout(maxWidth: 86);
      tp.paint(
        canvas,
        Offset(labelPos.dx - tp.width / 2, labelPos.dy - tp.height / 2),
      );
    }

    // Benchmark polygon
    final benchPath = Path();
    for (int i = 0; i < count; i++) {
      final p = pointAt(i, (axes[i].benchmark / 100.0).clamp(0.0, 1.0));
      if (i == 0) {
        benchPath.moveTo(p.dx, p.dy);
      } else {
        benchPath.lineTo(p.dx, p.dy);
      }
    }
    benchPath.close();
    canvas.drawPath(
      benchPath,
      Paint()
        ..color = secondary.withValues(alpha: 0.12)
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      benchPath,
      Paint()
        ..color = secondary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );

    // Current performance polygon
    final currPath = Path();
    for (int i = 0; i < count; i++) {
      final p = pointAt(i, (axes[i].current / 100.0).clamp(0.0, 1.0));
      if (i == 0) {
        currPath.moveTo(p.dx, p.dy);
      } else {
        currPath.lineTo(p.dx, p.dy);
      }
    }
    currPath.close();
    canvas.drawPath(
      currPath,
      Paint()
        ..color = primary.withValues(alpha: 0.28)
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      currPath,
      Paint()
        ..color = primary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );
  }

  @override
  bool shouldRepaint(covariant _RadarPainter oldDelegate) => true;
}
