import 'package:flutter/material.dart';

import 'demo_data.dart';
import 'formatters.dart';
import 'models.dart';

const _allDecksValue = '__all__';

class StatisticsPage extends StatefulWidget {
  const StatisticsPage({
    super.key,
    this.decks = demoDecks,
    this.allDeckStats = demoAllDeckStatistics,
    this.statsByDeck = demoDeckStatisticsByName,
    this.drawer,
  });

  final List<Deck> decks;
  final DeckStatistics allDeckStats;
  final Map<String, DeckStatistics> statsByDeck;
  final Widget? drawer;

  @override
  State<StatisticsPage> createState() => _StatisticsPageState();
}

class _StatisticsPageState extends State<StatisticsPage> {
  String? _selectedDeck;
  ReviewActivityRange _selectedRange = ReviewActivityRange.days30;

  DeckStatistics get _currentStats {
    final deck = _selectedDeck;
    if (deck == null) {
      return widget.allDeckStats;
    }
    return widget.statsByDeck[deck] ?? widget.allDeckStats;
  }

  @override
  Widget build(BuildContext context) {
    final stats = _currentStats;
    final series = stats.activityByRange[_selectedRange]!;
    final percentages = cardCountPercentages(
      stats.newCount,
      stats.learningCount,
      stats.youngCount,
      stats.matureCount,
    );

    final segments = <_CountSegment>[
      _CountSegment(
        label: 'New',
        count: stats.newCount,
        percent: percentages[0],
        color: const Color(0xFF1E50A2),
        textColor: Colors.white,
      ),
      _CountSegment(
        label: 'Learning',
        count: stats.learningCount,
        percent: percentages[1],
        color: const Color(0xFFBE3119),
        textColor: Colors.white,
      ),
      _CountSegment(
        label: 'Young',
        count: stats.youngCount,
        percent: percentages[2],
        color: const Color(0xFF68BE8D),
        textColor: const Color(0xFF1B1C22),
      ),
      _CountSegment(
        label: 'Mature',
        count: stats.matureCount,
        percent: percentages[3],
        color: const Color(0xFF00763F),
        textColor: Colors.white,
      ),
    ];

    final nonZeroSegments = segments.where((s) => s.count > 0).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF7F5EF),
      drawer: widget.drawer,
      drawerScrimColor: const Color(0x66000000),
      appBar: AppBar(
        leading: Builder(
          builder: (context) => IconButton(
            icon: const Icon(Icons.menu),
            tooltip: 'Open navigation menu',
            onPressed: () {
              final scaffold = Scaffold.of(context);
              if (scaffold.hasDrawer) {
                scaffold.openDrawer();
              }
            },
          ),
        ),
        titleSpacing: 8,
        title: PopupMenuButton<String>(
          tooltip: 'Filter by deck',
          onSelected: (value) {
            setState(() {
              _selectedDeck = value == _allDecksValue ? null : value;
            });
          },
          itemBuilder: (context) => [
            const PopupMenuItem<String>(
              value: _allDecksValue,
              child: Text('All decks'),
            ),
            for (final deck in widget.decks)
              PopupMenuItem<String>(value: deck.name, child: Text(deck.name)),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      _selectedDeck ?? 'All decks',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w500,
                        height: 22 / 18,
                      ),
                    ),
                  ),
                  const Icon(Icons.arrow_drop_down, size: 24),
                ],
              ),
              Text(
                'Statistics',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w400,
                  height: 17 / 13,
                  color: Colors.white.withValues(alpha: 0.85),
                ),
              ),
            ],
          ),
        ),
        backgroundColor: const Color(0xFF1E50A2),
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SectionContainer(
                showBottomBorder: true,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    _TodayMetric(
                      label: 'Reviewed today',
                      value: formatThousands(stats.reviewedToday),
                    ),
                    const SizedBox(width: 8),
                    _TodayMetric(
                      label: 'Study time',
                      value: '${stats.studyMinutes} min',
                    ),
                    const SizedBox(width: 8),
                    _TodayMetric(
                      label: 'Recall rate',
                      value: '${stats.recallRatePercent}%',
                    ),
                  ],
                ),
              ),
              _SectionContainer(
                showBottomBorder: true,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Review activity',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              height: 20 / 14,
                              color: Color(0xFF1B1C22),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          height: 36,
                          decoration: BoxDecoration(
                            color: const Color(0xFFECE9E0),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _RangeButton(
                                itemKey: const Key('stats_range_30d'),
                                label: '30 d',
                                isSelected:
                                    _selectedRange ==
                                    ReviewActivityRange.days30,
                                onTap: () => setState(
                                  () => _selectedRange =
                                      ReviewActivityRange.days30,
                                ),
                              ),
                              _RangeButton(
                                itemKey: const Key('stats_range_3m'),
                                label: '3 mo',
                                isSelected:
                                    _selectedRange ==
                                    ReviewActivityRange.months3,
                                onTap: () => setState(
                                  () => _selectedRange =
                                      ReviewActivityRange.months3,
                                ),
                              ),
                              _RangeButton(
                                itemKey: const Key('stats_range_1y'),
                                label: '1 y',
                                isSelected:
                                    _selectedRange == ReviewActivityRange.year1,
                                onTap: () => setState(
                                  () => _selectedRange =
                                      ReviewActivityRange.year1,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      reviewActivitySummary(
                        series.totalReviews,
                        series.dayCount,
                      ),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w400,
                        height: 18 / 13,
                        color: Color(0xFF565862),
                      ),
                    ),
                    const SizedBox(height: 4),
                    SizedBox(
                      height: 148,
                      child: Column(
                        children: [
                          SizedBox(
                            height: 132,
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 28,
                                  child: Column(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _AxisLabel(text: '${series.yMax}'),
                                      _AxisLabel(text: '${series.yMax ~/ 2}'),
                                      const _AxisLabel(text: '0'),
                                    ],
                                  ),
                                ),
                                Expanded(
                                  child: CustomPaint(
                                    size: Size.infinite,
                                    painter: _ReviewActivityChartPainter(
                                      bars: series.bars,
                                      yMax: series.yMax,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(left: 28),
                            child: SizedBox(
                              height: 16,
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  _AxisLabel(text: series.startLabel),
                                  _AxisLabel(text: series.midLabel),
                                  _AxisLabel(text: series.endLabel),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              _SectionContainer(
                showBottomBorder: true,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Card counts',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            height: 20 / 14,
                            color: Color(0xFF1B1C22),
                          ),
                        ),
                        Text(
                          cardCountLabel(stats.totalCards),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w400,
                            height: 18 / 13,
                            color: Color(0xFF565862),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 28,
                      child: nonZeroSegments.isEmpty
                          ? Container(
                              decoration: BoxDecoration(
                                color: const Color(0xFFECE9E0),
                                borderRadius: BorderRadius.circular(4),
                              ),
                            )
                          : Row(
                              children: [
                                for (
                                  var i = 0;
                                  i < nonZeroSegments.length;
                                  i++
                                ) ...[
                                  if (i > 0) const SizedBox(width: 2),
                                  Expanded(
                                    flex: nonZeroSegments[i].count,
                                    child: Container(
                                      height: 28,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: nonZeroSegments[i].color,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      alignment: Alignment.centerLeft,
                                      child: nonZeroSegments[i].percent >= 5
                                          ? FittedBox(
                                              fit: BoxFit.scaleDown,
                                              alignment: Alignment.centerLeft,
                                              child: Text(
                                                '${nonZeroSegments[i].percent}%',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w500,
                                                  height: 16 / 12,
                                                  color: nonZeroSegments[i]
                                                      .textColor,
                                                ),
                                              ),
                                            )
                                          : null,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        _LegendCell(segment: segments[0]),
                        const SizedBox(width: 16),
                        _LegendCell(segment: segments[1]),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        _LegendCell(segment: segments[2]),
                        const SizedBox(width: 16),
                        _LegendCell(segment: segments[3]),
                      ],
                    ),
                  ],
                ),
              ),
              _SectionContainer(
                showBottomBorder: false,
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Learning progress',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            height: 20 / 14,
                            color: Color(0xFF1B1C22),
                          ),
                        ),
                        Text(
                          '${stats.learnedPercent}% learned',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w400,
                            height: 18 / 13,
                            color: Color(0xFF565862),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (stats.progressRows.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          'No decks yet',
                          style: TextStyle(
                            fontSize: 13,
                            color: Color(0xFF565862),
                          ),
                        ),
                      )
                    else
                      for (var i = 0; i < stats.progressRows.length; i++) ...[
                        if (i > 0) const SizedBox(height: 6),
                        _MeterRow(progress: stats.progressRows[i]),
                      ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionContainer extends StatelessWidget {
  const _SectionContainer({
    required this.showBottomBorder,
    required this.padding,
    required this.child,
  });

  final bool showBottomBorder;
  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        border: showBottomBorder
            ? const Border(bottom: BorderSide(color: Color(0xFFDCD8CC)))
            : null,
      ),
      child: child,
    );
  }
}

class _TodayMetric extends StatelessWidget {
  const _TodayMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w400,
              height: 16 / 12,
              color: Color(0xFF565862),
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w500,
                height: 30 / 24,
                color: Color(0xFF1B1C22),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RangeButton extends StatelessWidget {
  const _RangeButton({
    required this.itemKey,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final Key itemKey;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      key: itemKey,
      color: isSelected ? const Color(0xFF1E50A2) : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 36),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  height: 16 / 12,
                  color: isSelected ? Colors.white : const Color(0xFF565862),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AxisLabel extends StatelessWidget {
  const _AxisLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w400,
          height: 16 / 12,
          color: Color(0xFF565862),
        ),
      ),
    );
  }
}

class _ReviewActivityChartPainter extends CustomPainter {
  const _ReviewActivityChartPainter({required this.bars, required this.yMax});

  final List<int> bars;
  final int yMax;

  @override
  void paint(Canvas canvas, Size size) {
    const topY = 8.0;
    const midY = 68.0;
    const baseY = 128.0;
    const chartHeight = baseY - topY;

    final gridPaint = Paint()
      ..color = const Color(0xFFDCD8CC)
      ..strokeWidth = 1;

    canvas.drawLine(Offset(0, topY), Offset(size.width, topY), gridPaint);
    canvas.drawLine(Offset(0, midY), Offset(size.width, midY), gridPaint);
    canvas.drawLine(Offset(0, baseY), Offset(size.width, baseY), gridPaint);

    if (bars.isEmpty || yMax <= 0) {
      return;
    }

    final barPaint = Paint()..color = const Color(0xFF1E50A2);
    final step = size.width / bars.length;
    final barWidth = (step * 0.8).clamp(2.0, 16.0);

    for (var i = 0; i < bars.length; i++) {
      final value = bars[i];
      if (value <= 0) {
        continue;
      }
      final ratio = (value / yMax).clamp(0.0, 1.0);
      final height = chartHeight * ratio;
      final left = i * step + (step - barWidth) / 2;
      final rect = RRect.fromLTRBAndCorners(
        left,
        baseY - height,
        left + barWidth,
        baseY,
        topLeft: const Radius.circular(4),
        topRight: const Radius.circular(4),
      );
      canvas.drawRRect(rect, barPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _ReviewActivityChartPainter oldDelegate) {
    return oldDelegate.bars != bars || oldDelegate.yMax != yMax;
  }
}

class _CountSegment {
  const _CountSegment({
    required this.label,
    required this.count,
    required this.percent,
    required this.color,
    required this.textColor,
  });

  final String label;
  final int count;
  final int percent;
  final Color color;
  final Color textColor;
}

class _LegendCell extends StatelessWidget {
  const _LegendCell({required this.segment});

  final _CountSegment segment;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: SizedBox(
        height: 20,
        child: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: segment.color,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                segment.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w400,
                  height: 18 / 13,
                  color: Color(0xFF1B1C22),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              formatThousands(segment.count),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w400,
                height: 18 / 13,
                color: Color(0xFF565862),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MeterRow extends StatelessWidget {
  const _MeterRow({required this.progress});

  final DeckProgress progress;

  @override
  Widget build(BuildContext context) {
    final factor = (progress.learnedPercent / 100).clamp(0.0, 1.0);
    return SizedBox(
      height: 26,
      child: Row(
        children: [
          SizedBox(
            width: 124,
            child: Text(
              progress.deckName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w400,
                height: 18 / 13,
                color: Color(0xFF1B1C22),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Container(
                height: 8,
                color: const Color(0xFFCFE6D9),
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: factor,
                  child: Container(
                    height: 8,
                    decoration: BoxDecoration(
                      color: const Color(0xFF00763F),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 36),
            child: Text(
              '${progress.learnedPercent}%',
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w400,
                height: 18 / 13,
                color: Color(0xFF565862),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
