import 'dart:math';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/use_cases/share_series.dart';
import 'package:votidien/ui/core/candidate_looks.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/theme.dart';

const _gridStepTenths = 100;
const _bottomLabels = 4;

/// One line, as the chart and its legend draw it.
class ChartLine {
  const ChartLine({
    required this.label,
    required this.color,
    required this.dash,
    required this.shares,
  });

  final String label;
  final Color color;

  /// Null for a plain line. The hues come back dashed, then dotted, so seven
  /// colours cover every candidate, as on the bars of the home screen.
  final List<int>? dash;
  final List<int?> shares;
}

/// Each candidate keeps the look of their place in the published list, so a
/// colour follows the person and never the rank.
List<ChartLine> chartLinesOf(
  List<ShareSeries> series,
  Map<String, Candidate> candidates,
) {
  final looks = looksOf(candidates.keys);
  return [
    for (final line in series)
      if ((candidates[line.candidateId], looks[line.candidateId]) case (
        final candidate?,
        final look?,
      ))
        ChartLine(
          label: candidate.name,
          color: look.hue,
          dash: look.dash,
          shares: line.shares,
        ),
  ];
}

/// Shares over time, on one axis in percent.
class ShareChart extends StatelessWidget {
  const ShareChart({
    required this.lines,
    required this.labels,
    required this.description,
    super.key,
  });

  final List<ChartLine> lines;

  /// One label per point of the X axis.
  final List<String> labels;

  /// What the chart shows, said to a screen reader in place of the drawing.
  final String description;

  double get _top {
    final highest = lines.expand((line) => line.shares).nonNulls.fold(0, max);
    return ((highest ~/ _gridStepTenths + 1) * _gridStepTenths).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final step = max(1, (labels.length / _bottomLabels).ceil());
    return Semantics(
      label: description,
      child: ExcludeSemantics(
        child: SizedBox(
          height: 220,
          child: LineChart(
            LineChartData(
              minY: 0,
              maxY: _top,
              borderData: FlBorderData(show: false),
              gridData: FlGridData(
                drawVerticalLine: false,
                horizontalInterval: _gridStepTenths.toDouble(),
                getDrawingHorizontalLine: (value) =>
                    const FlLine(color: baroLine, strokeWidth: 1),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(),
                rightTitles: const AxisTitles(),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 44,
                    interval: _gridStepTenths.toDouble(),
                    maxIncluded: false,
                    getTitlesWidget: (value, meta) =>
                        _AxisLabel('${value ~/ 10}\u00A0%'),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 26,
                    interval: step.toDouble(),
                    maxIncluded: false,
                    getTitlesWidget: (value, meta) =>
                        _AxisLabel(labels[value.toInt()]),
                  ),
                ),
              ),
              lineTouchData: LineTouchData(
                touchTooltipData: LineTouchTooltipData(
                  getTooltipColor: (spot) => baroBlue,
                  fitInsideHorizontally: true,
                  fitInsideVertically: true,
                  getTooltipItems: (spots) => [
                    for (final spot in spots)
                      LineTooltipItem(
                        '${lines[spot.barIndex].label} '
                        '${percentText(spot.y.toInt())}',
                        bodyStyle(
                          13,
                          weight: FontWeight.w600,
                          color: baroWhite,
                        ),
                      ),
                  ],
                ),
              ),
              lineBarsData: [
                for (final line in lines)
                  LineChartBarData(
                    color: line.color,
                    isStrokeCapRound: true,
                    isStrokeJoinRound: true,
                    dashArray: line.dash,
                    // A single point has no line to draw.
                    dotData: FlDotData(show: labels.length == 1),
                    spots: [
                      for (final (index, share) in line.shares.indexed)
                        if (share == null)
                          FlSpot.nullSpot
                        else
                          FlSpot(index.toDouble(), share.toDouble()),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AxisLabel extends StatelessWidget {
  const _AxisLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(text, style: bodyStyle(13, color: baroMuted)),
    );
  }
}

/// The names, so that a colour never has to speak alone.
class ChartLegend extends StatelessWidget {
  const ChartLegend({required this.lines, super.key});

  final List<ChartLine> lines;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 16,
      runSpacing: 8,
      children: [
        for (final line in lines)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox.square(
                dimension: 8,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: line.color,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(line.label, style: bodyStyle(13, color: baroBlue)),
            ],
          ),
      ],
    );
  }
}
