import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';

/// One bar of a [MiniBarChart].
class BarDatum {
  const BarDatum({required this.label, required this.value, this.tooltip});

  final String label;
  final int value;
  final String? tooltip;
}

/// A simple, accessible vertical bar chart with value labels.
class MiniBarChart extends StatelessWidget {
  const MiniBarChart({
    super.key,
    required this.data,
    this.height = 150,
    this.highlightLast = true,
  });

  final List<BarDatum> data;
  final double height;

  /// Draws the last bar (usually the current month) in the darker pink.
  final bool highlightLast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxValue = data.fold<int>(0, (m, d) => math.max(m, d.value));
    return Semantics(
      label: data.map((d) => '${d.tooltip ?? d.label}: ${d.value}').join(', '),
      excludeSemantics: true,
      child: SizedBox(
        height: height,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < data.length; i++)
              Expanded(
                child: Tooltip(
                  message:
                      '${data[i].tooltip ?? data[i].label}: ${data[i].value}',
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          data[i].value == 0 ? '' : '${data[i].value}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.text,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Expanded(
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: FractionallySizedBox(
                              heightFactor: maxValue == 0
                                  ? 0.03
                                  : math.max(0.03, data[i].value / maxValue),
                              widthFactor: 0.7,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: highlightLast && i == data.length - 1
                                      ? AppColors.primaryDark
                                      : AppColors.pastelPink,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(6),
                                    bottom: Radius.circular(2),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          data[i].label,
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                          style: theme.textTheme.labelSmall,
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
}

/// One slice of a [DonutChart].
class DonutSegment {
  const DonutSegment({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final int value;
  final Color color;
}

/// A donut chart with a centre label and a legend underneath or beside it.
class DonutChart extends StatelessWidget {
  const DonutChart({
    super.key,
    required this.segments,
    required this.centerValue,
    required this.centerLabel,
    this.size = 150,
  });

  final List<DonutSegment> segments;
  final String centerValue;
  final String centerLabel;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = segments.fold<int>(0, (sum, s) => sum + s.value);
    final chart = SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _DonutPainter(segments: segments, total: total),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                centerValue,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(centerLabel, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );

    final legend = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final segment in segments)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: segment.color,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.pastelPink, width: 0.5),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Flexible(
                  child: Text(
                    '${segment.label}  ${segment.value}',
                    style: theme.textTheme.bodyMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
      ],
    );

    return Semantics(
      label: segments.map((s) => '${s.label}: ${s.value}').join(', '),
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= size + 180) {
            return Row(
              children: [
                chart,
                const SizedBox(width: AppSpacing.xl),
                Expanded(child: legend),
              ],
            );
          }
          return Column(
            children: [
              chart,
              const SizedBox(height: AppSpacing.lg),
              legend,
            ],
          );
        },
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  const _DonutPainter({required this.segments, required this.total});

  final List<DonutSegment> segments;
  final int total;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.shortestSide * 0.14;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: (size.shortestSide - stroke) / 2,
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;

    if (total == 0) {
      canvas.drawArc(
        rect,
        0,
        math.pi * 2,
        false,
        paint..color = AppColors.softPink,
      );
      return;
    }

    const gap = 0.03;
    var start = -math.pi / 2;
    final visible = segments.where((s) => s.value > 0).toList();
    for (final segment in visible) {
      final sweep = segment.value / total * math.pi * 2;
      final drawSweep = visible.length > 1 ? math.max(0.0, sweep - gap) : sweep;
      canvas.drawArc(
        rect,
        start,
        drawSweep,
        false,
        paint..color = segment.color,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter oldDelegate) =>
      oldDelegate.total != total || oldDelegate.segments != segments;
}
