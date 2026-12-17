import 'dart:math';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/use_cases/share_series.dart';
import 'package:votidien/ui/core/candidate_looks.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/text_scaling.dart';
import 'package:votidien/ui/core/theme.dart';

const _gridStepTenths = 100;
const _bottomLabels = 4;

/// The sizes at the usual text size: the whole chart, and the room of the
/// labels on the left and at the bottom.
const _height = 220.0;
const _leftRoom = 44.0;
const _bottomRoom = 26.0;

/// The space above a label, and the least space between two dates.
const _labelGap = 8.0;

TextStyle _labelStyle() => bodyStyle(13, color: baroMuted);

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
    return Semantics(
      label: description,
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) =>
              _chart(context, constraints.maxWidth),
        ),
      ),
    );
  }

  /// The room of the labels grows as much as they do, and the chart with it,
  /// so that the curves keep their height. Dates that no longer fit four
  /// across are fewer.
  Widget _chart(BuildContext context, double width) {
    Size measured(String text, {TextScaler? scaler}) {
      return textSize(context, text, _labelStyle(), textScaler: scaler);
    }

    const percent = '00\u00A0%';
    final day = labels.firstOrNull ?? '';
    final date = measured(day);
    final leftRoom =
        _leftRoom +
        measured(percent).width -
        measured(percent, scaler: TextScaler.noScaling).width;
    final bottomRoom = max(_bottomRoom, date.height + _labelGap);
    // The first date stays inside the chart, half a date to the right of its
    // point: the next one must leave room for it.
    final perDay = (width - leftRoom) / max(labels.length - 1, 1);
    final step = max(
      (labels.length / _bottomLabels).ceil(),
      ((1.5 * date.width + _labelGap) / perDay).ceil(),
    );
    return SizedBox(
      height: _height - _bottomRoom + bottomRoom,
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
                reservedSize: leftRoom,
                interval: _gridStepTenths.toDouble(),
                maxIncluded: false,
                getTitlesWidget: (value, meta) =>
                    _AxisLabel('${value ~/ 10}\u00A0%'),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: bottomRoom,
                interval: step.toDouble(),
                maxIncluded: false,
                // The dates at the ends stay inside the chart.
                getTitlesWidget: (value, meta) => SideTitleWidget(
                  meta: meta,
                  space: 0,
                  fitInside: SideTitleFitInsideData.fromTitleMeta(
                    meta,
                    distanceFromEdge: 0,
                  ),
                  child: _AxisLabel(labels[value.toInt()]),
                ),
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
    );
  }
}

class _AxisLabel extends StatelessWidget {
  const _AxisLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: _labelGap),
      child: Text(text, style: _labelStyle()),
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
