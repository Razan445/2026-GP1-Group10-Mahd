import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../widgets/mahd_arabic_date_picker.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/arabic_number_formatter.dart';
import '../../services/pdf_export_service.dart';
import '../../services/cry_events_repository.dart';
import '../../services/firestore_service.dart';
import '../../services/monitoring_service.dart';
import '../../widgets/app_snack_bar.dart';
import '../../widgets/primary_button.dart';

// ──────────────────────────────────────────────
//  Data model
// ──────────────────────────────────────────────

enum HistoryEventType { cry, unclassified }

enum ExportPeriod { daily, weekly, monthly, custom }

class HistoryEvent {
  const HistoryEvent({
    required this.type,
    required this.title,
    required this.description,
    required this.timestamp,
    this.temperature,
    this.humidity,
    this.confidence,
  });

  final HistoryEventType type;
  final String title;
  final String description;
  final DateTime timestamp;

  /// Room temperature recorded at the moment of the cry event (e.g. "24°م")
  final String? temperature;

  /// Room humidity recorded at the moment of the cry event (e.g. "45%")
  final String? humidity;

  /// Optional confidence percentage label (e.g. "٨٦٪")
  final String? confidence;
}

class _DayStat {
  const _DayStat({required this.dayLabel, required this.count});
  final String dayLabel;
  final int count;
}

class _CauseStat {
  const _CauseStat({required this.label, required this.percentage});
  final String label;
  final double percentage;
}

// ──────────────────────────────────────────────
//  Mock data  🔧  Replace with real API data
// ──────────────────────────────────────────────
// Production list events are read from Firestore; no simulated cry, sensor,
// classification or confidence data may appear in the monitoring history.

// Report statistics are calculated from Firestore events, not mock values.
const _dailySlotRanges = [
  '١٢ص - ٣ص', '٣ص - ٦ص', '٦ص - ٩ص', '٩ص - ١٢م',
  '١٢م - ٣م', '٣م - ٦م', '٦م - ٩م', '٩م - ١٢ص',
];

// ──────────────────────────────────────────────
//  Screen
// ──────────────────────────────────────────────
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  late final Stream<List<MahdCryEvent>> _eventsStream;
  List<MahdCryEvent>? _visibleCryEvents;

  @override
  void initState() {
    super.initState();
    _eventsStream = CryEventsRepository.instance.watchEvents();
  }

  static String _confidenceLabel(double value) {
    if (!value.isFinite || value < 0 || value > 1) return '—';
    final percentage = value * 100;
    return '${ArabicNumberFormatter.toArabic(percentage.toStringAsFixed(1))}٪';
  }

  Future<void> _openExportSheet(BuildContext context) async {
    // PDF report aggregation uses real Firestore events and monitoring sessions.
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ExportReportSheet(
        events: List<MahdCryEvent>.of(_visibleCryEvents ?? const <MahdCryEvent>[]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Header with top-left Export button ─────────────────
          _HistoryHeader(onExportTap: () => _openExportSheet(context)),

          // ── Live cry events from the existing nested Firestore sessions ───
          Expanded(
            child: StreamBuilder<List<MahdCryEvent>>(
              stream: _eventsStream,
              builder: (context, snapshot) {
                if (!snapshot.hasData && !snapshot.hasError) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(child: Text('تعذر تحميل سجل المراقبة'));
                }
                _visibleCryEvents = snapshot.data ?? const <MahdCryEvent>[];
                final events = _visibleCryEvents!
                    .map((item) {
                  final isUnclassified =
                      item.cause.trim().toLowerCase() == 'unclassified';
                  final hasSecondary = !isUnclassified &&
                      item.secondaryCause != null &&
                      item.secondaryCause!.trim().isNotEmpty;

                  String title;
                  String? badgeConfidence;

                  if (isUnclassified) {
                    title = 'بكاء - السبب غير محدد';
                    badgeConfidence = null;
                  } else if (hasSecondary) {
                    final primaryPct = item.confidence != null
                        ? ' (${_confidenceLabel(item.confidence!)})'
                        : '';
                    final secondaryPct = item.secondaryConfidence != null
                        ? ' (${_confidenceLabel(item.secondaryConfidence!)})'
                        : '';
                    title =
                        'بكاء - ${mahdCryLabelArabic(item.cause)}$primaryPct '
                        'أو ${mahdCryLabelArabic(item.secondaryCause!)}$secondaryPct';
                    badgeConfidence = null;
                  } else {
                    title = 'بكاء - ${mahdCryLabelArabic(item.cause)}';
                    badgeConfidence = item.confidence == null
                        ? null
                        : _confidenceLabel(item.confidence!);
                  }

                  return HistoryEvent(
                    type: HistoryEventType.cry,
                    title: title,
                    description: '',
                    timestamp: item.detectedAt,
                    confidence: badgeConfidence,
                    temperature: item.temperature == null
                        ? null
                        : '${ArabicNumberFormatter.toArabic(item.temperature.toString())}°م',
                    humidity: item.humidity == null
                        ? null
                        : '${ArabicNumberFormatter.toArabic(item.humidity.toString())}٪',
                  );
                }).toList(growable: false);
                return events.isEmpty
                    ? const _EmptyState()
                    : _HistoryList(events: events);
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ──────────────────────────────────────────────────────────────
//  Header
// ──────────────────────────────────────────────────────────────
class _HistoryHeader extends StatelessWidget {
  const _HistoryHeader({required this.onExportTap});

  final VoidCallback onExportTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text('السجل', style: AppTextStyles.screenTitle),
          InkWell(
            onTap: onExportTap,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(14),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x1FCE7E52),
                    blurRadius: 10,
                    offset: Offset(0, 3),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.ios_share_rounded,
                    size: 16,
                    color: Colors.white,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'تصدير السجل',
                    style: AppTextStyles.buttonText.copyWith(
                      fontSize: 12.5,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ──────────────────────────────────────────────
//  Export & Period Selection Sheet + Report Graphs
// ──────────────────────────────────────────────
class _ExportReportSheet extends StatefulWidget {
  const _ExportReportSheet({required this.events});

  final List<MahdCryEvent> events;

  @override
  State<_ExportReportSheet> createState() => _ExportReportSheetState();
}

class _ExportReportSheetState extends State<_ExportReportSheet> {
  ExportPeriod _selectedPeriod = ExportPeriod.weekly;
  DateTime _customStart = DateTime.now().subtract(const Duration(days: 6));
  DateTime _customEnd = DateTime.now();
  List<_DayStat> _exportedStats = const [];
  List<_CauseStat> _exportedCauses = const [];
  int _exportedTotal = 0;
  String _exportedDuration = '٠ دقيقة';
  String _exportedLatestCause = 'لا يوجد';
  bool _isExporting = false;
  bool _showExportedGraphs = false;
  int _touchedBarIndex = -1;

  String get _periodLabel {
    switch (_selectedPeriod) {
      case ExportPeriod.daily:
        return 'يوم';
      case ExportPeriod.weekly:
        return 'أسبوع';
      case ExportPeriod.monthly:
        return 'شهر';
      case ExportPeriod.custom:
        return 'فترة مخصصة';
    }
  }

  String _formatDate(DateTime d) => ArabicNumberFormatter.toArabic(
        '${d.day}/${d.month}/${d.year}',
      );

  DateTime get _rangeStart {
    final today = DateTime.now();
    switch (_selectedPeriod) {
      case ExportPeriod.daily:
        return DateTime(today.year, today.month, today.day);
      case ExportPeriod.weekly:
        return DateTime(today.year, today.month, today.day)
            .subtract(const Duration(days: 6));
      case ExportPeriod.monthly:
        return DateTime(today.year, today.month);
      case ExportPeriod.custom:
        return DateTime(_customStart.year, _customStart.month, _customStart.day);
    }
  }

  DateTime get _rangeEndExclusive {
    final today = DateTime.now();
    switch (_selectedPeriod) {
      case ExportPeriod.daily:
      case ExportPeriod.weekly:
        return DateTime(today.year, today.month, today.day + 1);
      case ExportPeriod.monthly:
        return DateTime(today.year, today.month + 1);
      case ExportPeriod.custom:
        return DateTime(_customEnd.year, _customEnd.month, _customEnd.day + 1);
    }
  }

  String get _dateRangeLabel {
    final start = _rangeStart;
    final end = _rangeEndExclusive.subtract(const Duration(days: 1));
    return _formatDate(start) == _formatDate(end)
        ? _formatDate(start)
        : '${_formatDate(start)} - ${_formatDate(end)}';
  }

  String get _chartTitle {
    switch (_selectedPeriod) {
      case ExportPeriod.daily:
        return 'أحداث البكاء خلال اليوم';
      case ExportPeriod.weekly:
        return 'أحداث البكاء خلال الأسبوع';
      case ExportPeriod.monthly:
        return 'أحداث البكاء خلال الشهر';
      case ExportPeriod.custom:
        return 'أحداث البكاء خلال الفترة المحددة';
    }
  }

  List<_DayStat> get _activeStats => _exportedStats;

  List<_DayStat> _calculateTrends(List<MahdCryEvent> events) {
    final start = _rangeStart;
    final end = _rangeEndExclusive;
    if (_selectedPeriod == ExportPeriod.daily) {
      final counts = List<int>.filled(8, 0);
      for (final event in events) {
        counts[event.detectedAt.toLocal().hour ~/ 3]++;
      }
      const labels = ['١٢ص', '٣ص', '٦ص', '٩ص', '١٢م', '٣م', '٦م', '٩م'];
      return List.generate(8, (i) => _DayStat(dayLabel: labels[i], count: counts[i]));
    }

    // Calendar-day differences are used instead of elapsed 24-hour periods,
    // so DST transitions cannot shift a day's events to another slot.
    final days = DateTime(end.year, end.month, end.day)
        .difference(DateTime(start.year, start.month, start.day)).inDays;
    // For long custom ranges, divide the range into up to seven comparable slots.
    final bucketSize = _selectedPeriod == ExportPeriod.monthly
        ? 7
        : (days <= 7 ? 1 : (days / 7).ceil());
    final buckets = (days / bucketSize).ceil();
    final counts = List<int>.filled(buckets, 0);
    for (final event in events) {
      final time = event.detectedAt.toLocal();
      final day = DateTime(time.year, time.month, time.day);
      final index = day.difference(start).inDays ~/ bucketSize;
      if (index >= 0 && index < counts.length) counts[index]++;
    }
    return List.generate(buckets, (i) {
      final date = start.add(Duration(days: i * bucketSize));
      final label = ArabicNumberFormatter.toArabic('${date.day}/${date.month}');
      return _DayStat(dayLabel: label, count: counts[i]);
    });
  }

  List<_CauseStat> _calculateCauses(List<MahdCryEvent> events) {
    if (events.isEmpty) return const [_CauseStat(label: 'لا توجد أحداث', percentage: 0)];
    final counts = <String, int>{};
    for (final event in events) {
      final label = mahdCryLabelArabic(event.cause);
      counts[label] = (counts[label] ?? 0) + 1;
    }
    final entries = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    // Keep the one-page PDF readable when the model has many cause labels.
    final displayed = entries.take(4).map((entry) => _CauseStat(
      label: entry.key,
      percentage: entry.value / events.length,
    )).toList();
    if (entries.length > 4) {
      final remaining = entries.skip(4).fold<int>(0, (sum, e) => sum + e.value);
      displayed.add(_CauseStat(label: 'أسباب أخرى', percentage: remaining / events.length));
    }
    return displayed;
  }

  Future<String> _loadMonitoringDuration(DateTime start, DateTime end) async {
    final snapshot = await FirestoreService.instance.watchSessions().first;
    // Sum the actual elapsed time of EVERY monitoring session, including
    // sessions with no cry events. CryData must never drive this duration.
    // Preserve seconds until after aggregation: truncating each session to
    // whole minutes undercounts many short monitoring sessions.
    var totalSeconds = 0;
    final now = DateTime.now();
    for (final session in snapshot.docs) {
      final data = session.data();
      final started = data['startTime'];
      if (started is! Timestamp) continue;
      final sessionStart = started.toDate().toLocal();
      final stopped = data['endTime'];
      // A stale Firestore session marked 'active' must not keep accumulating
      // hours after the microphone/app has stopped. Count an unfinished session
      // only if it is the session actively monitored in this app process.
      final isCurrentActiveSession =
          data['status'] == 'active' &&
          session.id == MonitoringService.instance.activeSessionId &&
          MonitoringService.instance.isMonitoring;
      final DateTime? sessionEnd = stopped is Timestamp
          ? stopped.toDate().toLocal()
          : isCurrentActiveSession ? now : null;
      if (sessionEnd == null || !sessionEnd.isAfter(sessionStart)) continue;
      final overlapStart = sessionStart.isAfter(start) ? sessionStart : start;
      final overlapEnd = sessionEnd.isBefore(end) ? sessionEnd : end;
      if (overlapEnd.isAfter(overlapStart)) {
        totalSeconds += overlapEnd.difference(overlapStart).inSeconds;
      }
    }
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    final parts = <String>[];
    if (hours > 0) parts.add('$hours ساعة');
    if (minutes > 0) parts.add('$minutes دقيقة');
    if (seconds > 0 || parts.isEmpty) parts.add('$seconds ثانية');
    return ArabicNumberFormatter.toArabic(parts.join(' و'));
  }

  Future<void> _pickCustomDate({required bool isStart}) async {
    final initial = isStart ? _customStart : _customEnd;
    // Reuse the exact Arabic-number date picker used by the reminders calendar.
    final picked = await showMahdArabicDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2024, 1, 1),
      lastDate: DateTime(2035, 12, 31),
    );

    if (picked == null) return;
    setState(() {
      _showExportedGraphs = false;
      if (isStart) {
        _customStart = picked;
        if (_customEnd.isBefore(_customStart)) {
          _customEnd = _customStart;
        }
      } else {
        _customEnd = picked;
        if (_customStart.isAfter(_customEnd)) {
          _customStart = _customEnd;
        }
      }
    });
  }

  Future<void> _handleExport() async {
    if (_isExporting) return;

    setState(() => _isExporting = true);

    try {
      // Export from the same successfully loaded data used by the visible
      // monitoring log. A separate watchEvents().first can yield an early
      // empty aggregate while nested Firestore listeners are still loading.
      final allEvents = widget.events;
      final rangeStart = _rangeStart;
      final rangeEnd = _rangeEndExclusive;
      final events = allEvents.where((event) {
        final time = event.detectedAt.toLocal();
        return !time.isBefore(rangeStart) && time.isBefore(rangeEnd);
      }).toList()
        ..sort((a, b) => b.detectedAt.compareTo(a.detectedAt));
      final stats = _calculateTrends(events);
      final causes = _calculateCauses(events);
      final duration = await _loadMonitoringDuration(rangeStart, rangeEnd);
      final latestCause = events.isEmpty
          ? 'لا يوجد'
          : mahdCryLabelArabic(events.first.cause);
      final maxCount = stats.map((e) => e.count).reduce((a, b) => a > b ? a : b);
      final peakIndex = stats.indexWhere((e) => e.count == maxCount);
      final peakSlotHint = (_selectedPeriod == ExportPeriod.daily && maxCount > 0)
          ? 'أكثر فترة بكاء: ${_dailySlotRanges[peakIndex]}'
          : null;

      await PdfExportService.instance.exportMonitoringReport(
        periodLabel: _periodLabel,
        dateRangeLabel: _dateRangeLabel,
        totalCryEvents: ArabicNumberFormatter.formatInt(events.length),
        monitoringDuration: duration,
        latestCause: latestCause,
        chartTitle: _chartTitle,
        peakSlotHint: peakSlotHint,
        trendStats: stats
            .map((s) => ReportTrendItem(label: s.dayLabel, count: s.count))
            .toList(),
        causeStats: causes
            .map((c) => ReportCauseItem(label: c.label, percentage: c.percentage))
            .toList(),
      );

      if (!mounted) return;
      setState(() {
        _exportedStats = stats;
        _exportedCauses = causes;
        _exportedTotal = events.length;
        _exportedDuration = duration;
        _exportedLatestCause = latestCause;
        _showExportedGraphs = true;
      });
      AppSnackBar.show(
        context,
        'تم تجهيز تقرير PDF وفتح خيارات المشاركة',
        type: AppSnackBarType.success,
      );
    } catch (e) {
      debugPrint('PDF export error: $e');
      if (!mounted) return;
      // نعرض الرسوم البيانية للتقرير حتى لو ألغى المستخدم نافذة المشاركة
      // Do not claim export succeeded when PDF generation or sharing failed.
      AppSnackBar.show(
        context,
        'تعذر تصدير ملف PDF، حاولي مرة أخرى',
        type: AppSnackBarType.error,
      );
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.88;

    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: const BoxDecoration(
        color: AppColors.backgroundCream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.borderBeige,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ── Sheet Header ───────────────────────────────────
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _showExportedGraphs
                                  ? 'ملخص وتقرير السجل المُصدَّر'
                                  : 'تصدير تقرير السجل',
                              style: AppTextStyles.screenTitle.copyWith(
                                fontSize: 18,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              _showExportedGraphs
                                  ? 'الفترة: $_periodLabel ($_dateRangeLabel)'
                                  : 'حددي المدة الزمنية لتصدير التقرير وعرض الإحصائيات',
                              style: AppTextStyles.helperText.copyWith(
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(
                            Icons.close_rounded,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    // ── Period Selector (يوم، أسبوع، شهر، فترة مخصصة) ──
                    _PeriodSelectorBar(
                      selected: _selectedPeriod,
                      onChanged: (p) {
                        if (_isExporting) return;
                        setState(() {
                        _selectedPeriod = p;
                        _touchedBarIndex = -1;
                        _showExportedGraphs = false;
                        });
                      },
                    ),

                    // ── Custom Date Range Picker (when custom is chosen) ──
                    if (_selectedPeriod == ExportPeriod.custom) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.cardSurface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.borderBeige),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: _DateBox(
                                label: 'من تاريخ',
                                dateText: _formatDate(_customStart),
                                onTap: () => _pickCustomDate(isStart: true),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _DateBox(
                                label: 'إلى تاريخ',
                                dateText: _formatDate(_customEnd),
                                onTap: () => _pickCustomDate(isStart: false),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else ...[
                      const SizedBox(height: 12),
                      Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.backgroundBeige,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            'الفترة المحددة: $_dateRangeLabel',
                            style: AppTextStyles.helperText.copyWith(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: 18),

                    // ── Export Button ──────────────────────────────────
                    PrimaryButton(
                      label: _showExportedGraphs
                          ? 'إعادة تصدير ملف PDF'
                          : 'تصدير التقرير',
                      isLoading: _isExporting,
                      onPressed: _handleExport,
                    ),

                    // ── Report Graphs (Shown once user exports) ─────────
                    if (_showExportedGraphs) ...[
                      const SizedBox(height: 22),
                      _SummaryTiles(
                        total: _exportedTotal,
                        duration: _exportedDuration,
                        latestCause: _exportedLatestCause,
                      ),
                      const SizedBox(height: 16),
                      _CryingBarChartCard(
                        period: _selectedPeriod,
                        stats: _activeStats,
                        chartTitle: _chartTitle,
                        touchedIndex: _touchedBarIndex,
                        onBarTouched: (i) =>
                            setState(() => _touchedBarIndex = i),
                      ),
                      const SizedBox(height: 16),
                      _CauseDistributionCard(stats: _exportedCauses),
                    ],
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

class _PeriodSelectorBar extends StatelessWidget {
  const _PeriodSelectorBar({
    required this.selected,
    required this.onChanged,
  });

  final ExportPeriod selected;
  final ValueChanged<ExportPeriod> onChanged;

  @override
  Widget build(BuildContext context) {
    const items = [
      (ExportPeriod.daily, 'يوم'),
      (ExportPeriod.weekly, 'أسبوع'),
      (ExportPeriod.monthly, 'شهر'),
      (ExportPeriod.custom, 'فترة مخصصة'),
    ];

    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.backgroundBeige,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: items.map((item) {
          final isSelected = selected == item.$1;
          return Expanded(
            child: GestureDetector(
              onTap: () => onChanged(item.$1),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isSelected ? AppColors.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Text(
                  item.$2,
                  style: AppTextStyles.fieldLabel.copyWith(
                    color: isSelected ? Colors.white : AppColors.textSecondary,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                    fontSize: 12,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _DateBox extends StatelessWidget {
  const _DateBox({
    required this.label,
    required this.dateText,
    required this.onTap,
  });

  final String label;
  final String dateText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.backgroundCream,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.borderLight),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.calendar_today_rounded,
              size: 15,
              color: AppColors.primary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: AppTextStyles.helperText.copyWith(fontSize: 10.5),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    dateText,
                    style: AppTextStyles.cardTitle.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ──────────────────────────────────────────────
//  Summary tiles (displayed after export)
// ──────────────────────────────────────────────
class _SummaryTiles extends StatelessWidget {
  const _SummaryTiles({required this.total, required this.duration, required this.latestCause});

  final int total;
  final String duration;
  final String latestCause;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _SummaryTile(
          label: 'أحداث البكاء',
          value: ArabicNumberFormatter.formatInt(total),
          icon: Icons.graphic_eq_rounded,
          iconBg: AppColors.iconBg,
          iconColor: AppColors.primary,
          fullWidth: true,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            _SummaryTile(
              label: 'مدة المراقبة',
              value: duration,
              icon: Icons.timer_outlined,
              iconBg: AppColors.successBg,
              iconColor: AppColors.success,
            ),
            const SizedBox(width: 12),
            _SummaryTile(
              label: 'آخر سبب محتمل',
              value: latestCause,
              icon: Icons.restaurant_outlined,
              iconBg: AppColors.backgroundBeige,
              iconColor: AppColors.primaryLight,
            ),
          ],
        ),
      ],
    );
  }
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    this.fullWidth = false,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final bool fullWidth;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      width: fullWidth ? double.infinity : null,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A785037),
            blurRadius: 12,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 19, color: iconColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: AppTextStyles.cardTitle.copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                Text(
                  label,
                  style: AppTextStyles.helperText.copyWith(fontSize: 11),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return fullWidth ? card : Expanded(child: card);
  }
}

// ──────────────────────────────────────────────
//  Crying bar chart card
// ──────────────────────────────────────────────
class _CryingBarChartCard extends StatelessWidget {
  const _CryingBarChartCard({
    required this.period,
    required this.stats,
    required this.chartTitle,
    required this.touchedIndex,
    required this.onBarTouched,
  });

  final ExportPeriod period;
  final List<_DayStat> stats;
  final String chartTitle;
  final int touchedIndex;
  final ValueChanged<int> onBarTouched;

  @override
  Widget build(BuildContext context) {
    final maxCount = stats.map((e) => e.count).reduce((a, b) => a > b ? a : b);
    final unit = maxCount <= 4 ? 2 : 10;
    final maxY = ((maxCount / unit).ceil() * unit).clamp(2, 200).toDouble();

    final peakIndex = stats.indexWhere((e) => e.count == maxCount);
    final showPeak = period == ExportPeriod.daily && maxCount > 0;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A785037),
            blurRadius: 16,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            chartTitle,
            style: AppTextStyles.cardTitle.copyWith(
              fontWeight: FontWeight.w600,
              fontSize: 14,
            ),
          ),
          if (showPeak) ...[
            const SizedBox(height: 4),
            Text(
              'أكثر فترة بكاء: ${_dailySlotRanges[peakIndex]}',
              style: AppTextStyles.helperText.copyWith(
                fontSize: 11.5,
                color: AppColors.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 20),
          SizedBox(
            height: 160,
            child: BarChart(
              BarChartData(
                alignment: BarChartAlignment.spaceAround,
                maxY: maxY,
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => AppColors.darkSurface,
                    getTooltipItem: (group, groupIndex, rod, rodIndex) {
                      return BarTooltipItem(
                        ArabicNumberFormatter.formatInt(rod.toY.toInt()),
                        AppTextStyles.helperText.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      );
                    },
                  ),
                  touchCallback: (event, response) {
                    if (response == null ||
                        response.spot == null ||
                        !event.isInterestedForInteractions) {
                      onBarTouched(-1);
                      return;
                    }
                    onBarTouched(response.spot!.touchedBarGroupIndex);
                  },
                ),
                titlesData: FlTitlesData(
                  show: true,
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (value, meta) {
                        final i = value.toInt();
                        if (i < 0 || i >= stats.length) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            stats[i].dayLabel,
                            style: AppTextStyles.helperText.copyWith(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        );
                      },
                      reservedSize: 26,
                    ),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: maxY / 2,
                      reservedSize: 28,
                      getTitlesWidget: (value, meta) {
                        if (value == 0 ||
                            value == maxY / 2 ||
                            value == maxY) {
                          return Text(
                            ArabicNumberFormatter.formatInt(value.toInt()),
                            style: AppTextStyles.helperText.copyWith(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                            ),
                          );
                        }
                        return const SizedBox.shrink();
                      },
                    ),
                  ),
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                ),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: maxY / 2,
                  getDrawingHorizontalLine: (value) => const FlLine(
                    color: AppColors.borderLight,
                    strokeWidth: 1,
                    dashArray: [4, 4],
                  ),
                ),
                borderData: FlBorderData(show: false),
                barGroups: stats.asMap().entries.map((entry) {
                  final i = entry.key;
                  final stat = entry.value;
                  final isTouched = i == touchedIndex;

                  return BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: stat.count.toDouble(),
                        color: isTouched
                            ? AppColors.primaryDark
                            : AppColors.primary,
                        width: period == ExportPeriod.daily ? 18 : 22,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(8),
                        ),
                        backDrawRodData: BackgroundBarChartRodData(
                          show: true,
                          toY: maxY,
                          color: AppColors.backgroundBeige,
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ──────────────────────────────────────────────
//  Cause distribution card
// ──────────────────────────────────────────────
class _CauseDistributionCard extends StatelessWidget {
  const _CauseDistributionCard({required this.stats});

  final List<_CauseStat> stats;

  @override
  Widget build(BuildContext context) {
    final maxPct = stats.map((e) => e.percentage).reduce(
      (a, b) => a > b ? a : b,
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A785037),
            blurRadius: 16,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'توزيع الأسباب المحتملة',
            style: AppTextStyles.cardTitle.copyWith(
              fontWeight: FontWeight.w600,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 16),
          ...stats.map(
            (stat) => _CauseRow(stat: stat, maxPct: maxPct),
          ),
        ],
      ),
    );
  }
}

class _CauseRow extends StatelessWidget {
  const _CauseRow({required this.stat, required this.maxPct});

  final _CauseStat stat;
  final double maxPct;

  @override
  Widget build(BuildContext context) {
    final isTop = stat.percentage == maxPct;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                stat.label,
                style: AppTextStyles.helperText.copyWith(
                  fontSize: 12.5,
                  color: AppColors.textPrimary,
                  fontWeight: isTop ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
              Text(
                ArabicNumberFormatter.toArabicPercentage(
                  '${(stat.percentage * 100).toInt()}%',
                ),
                style: AppTextStyles.helperText.copyWith(
                  fontSize: 12.5,
                  color: isTop ? AppColors.primary : AppColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          LayoutBuilder(
            builder: (context, constraints) {
              return Stack(
                children: [
                  Container(
                    height: 8,
                    width: constraints.maxWidth,
                    decoration: BoxDecoration(
                      color: AppColors.backgroundBeige,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  Container(
                    height: 8,
                    width: constraints.maxWidth * stat.percentage,
                    decoration: BoxDecoration(
                      color: isTop ? AppColors.primary : AppColors.primaryLight,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

// ──────────────────────────────────────────────
//  Grouped list
// ──────────────────────────────────────────────
class _HistoryList extends StatelessWidget {
  const _HistoryList({required this.events});

  final List<HistoryEvent> events;

  /// Groups events by date label (today / yesterday / date string)
  Map<String, List<HistoryEvent>> _group() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));

    final Map<String, List<HistoryEvent>> groups = {};

    for (final e in events) {
    final d = DateTime(
      e.timestamp.year,
      e.timestamp.month,
      e.timestamp.day,
    );

    final day =
        ArabicNumberFormatter.formatInt(d.day);

    final year =
        ArabicNumberFormatter.formatInt(d.year);

    final fullDate =
        '${_weekday(d.weekday)} $day ${_month(d.month)} $year';

    String key;

    if (d == today) {
      key = 'اليوم · $fullDate';
    } else if (d == yesterday) {
      key = 'أمس · $fullDate';
    } else {
      key = fullDate;
    }

      groups.putIfAbsent(key, () => []).add(e);
    }
    return groups;
  }

  String _weekday(int w) {
    const days = [
      'الاثنين',
      'الثلاثاء',
      'الأربعاء',
      'الخميس',
      'الجمعة',
      'السبت',
      'الأحد',
    ];
    return days[(w - 1) % 7];
  }

  String _month(int m) {
    const months = [
      'يناير',
      'فبراير',
      'مارس',
      'أبريل',
      'مايو',
      'يونيو',
      'يوليو',
      'أغسطس',
      'سبتمبر',
      'أكتوبر',
      'نوفمبر',
      'ديسمبر',
    ];
    return months[m - 1];
  }

  @override
  Widget build(BuildContext context) {
    final groups = _group();

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      children: [
        for (final entry in groups.entries) ...[
          // ── Date label ─────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.only(bottom: 10, top: 4),
            child: Text(
              entry.key,
              style: AppTextStyles.helperText.copyWith(
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
                fontSize: 12,
              ),
            ),
          ),
          // ── Event cards ─────────────────────────────────────────
          ...entry.value.map((e) => _EventCard(event: e)),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

// ──────────────────────────────────────────────
//  Event card (Cry + Temperature & Humidity)
// ──────────────────────────────────────────────
class _EventCard extends StatelessWidget {
  const _EventCard({required this.event});

  final HistoryEvent event;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.borderLight, width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A785037),
            blurRadius: 12,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // ── Icon ─────────────────────────────────────────────
              _EventIcon(event: event),
              const SizedBox(width: 12),

              // ── Text ─────────────────────────────────────────────
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event.title,
                      style: AppTextStyles.cardTitle.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _formatTime(event.timestamp),
                      style: AppTextStyles.helperText.copyWith(fontSize: 11.5),
                    ),
                  ],
                ),
              ),

              // ── Confidence badge ──────────────────────────────────
              if (event.confidence != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.unclassified,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    event.confidence!,
                    style: AppTextStyles.helperText.copyWith(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ],
          ),

          if (event.temperature != null || event.humidity != null)
            const SizedBox(height: 10),

          // ── Room Temperature & Humidity at the time of crying ──
          // GP1: no sensor = no invented row. GP2: display each real reading.
          if (event.temperature != null || event.humidity != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: AppColors.backgroundCream,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  if (event.temperature != null)
                    Expanded(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.thermostat_rounded,
                              size: 15, color: AppColors.primary),
                          const SizedBox(width: 5),
                          Text('درجة الحرارة: ',
                              style: AppTextStyles.featureDesc.copyWith(
                                fontSize: 11,
                                color: AppColors.textSecondary,
                              )),
                          Text(event.temperature!,
                              style: AppTextStyles.cardTitle.copyWith(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              )),
                        ],
                      ),
                    ),
                  if (event.temperature != null && event.humidity != null) ...[
                    const SizedBox(width: 12),
                    Container(width: 1, height: 14, color: AppColors.borderBeige),
                    const SizedBox(width: 12),
                  ],
                  if (event.humidity != null)
                    Expanded(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.water_drop_outlined,
                              size: 15, color: AppColors.success),
                          const SizedBox(width: 5),
                          Text('الرطوبة: ',
                              style: AppTextStyles.featureDesc.copyWith(
                                fontSize: 11,
                                color: AppColors.textSecondary,
                              )),
                          Text(event.humidity!,
                              style: AppTextStyles.cardTitle.copyWith(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              )),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _formatTime(DateTime dt) {
    final h = dt.hour > 12
        ? dt.hour - 12
        : dt.hour == 0
            ? 12
            : dt.hour;
    final period = dt.hour >= 12 ? 'م' : 'ص';
    final m = dt.minute.toString().padLeft(2, '0');
    return ArabicNumberFormatter.toArabic('$h:$m $period');
  }
}

// ──────────────────────────────────────────────
//  Event icon widget
// ──────────────────────────────────────────────
class _EventIcon extends StatelessWidget {
  const _EventIcon({required this.event});

  final HistoryEvent event;

  @override
  Widget build(BuildContext context) {
    final bool isCry = event.type == HistoryEventType.cry;

    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: isCry ? AppColors.iconBg : AppColors.unclassified,
        borderRadius: BorderRadius.circular(13),
      ),
      alignment: Alignment.center,
      child: Icon(
        isCry ? Icons.graphic_eq_rounded : Icons.access_time_rounded,
        color: isCry ? AppColors.primary : AppColors.textSecondary,
        size: 20,
      ),
    );
  }
}

// ──────────────────────────────────────────────
//  Empty state
// ──────────────────────────────────────────────
class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: const BoxDecoration(
                color: AppColors.iconBg,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.access_time_rounded,
                size: 40,
                color: AppColors.primaryLight,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'لا توجد أحداث مسجّلة',
              style: AppTextStyles.screenTitle.copyWith(fontSize: 18),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'ابدئي جلسة مراقبة وستظهر الأحداث هنا مع أوقاتها.',
              style: AppTextStyles.helperText,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
