import 'dart:math' as math;
import 'package:flutter/gestures.dart' show PointerHoverEvent;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/step_repository.dart';
import '../models/daily_steps.dart';
import '../logic/stats_calculator.dart';
import 'stepflow_theme.dart';

const Color _achievedColor = Color(0xFF16A34A);
const Color _nearColor = Color(0xFFF59E0B);
const Color _lowColor = Color(0xFFDC2626);

Color _colorForLevel(StepGoalLevel level) {
  switch (level) {
    case StepGoalLevel.achieved:
      return _achievedColor;
    case StepGoalLevel.near:
      return _nearColor;
    case StepGoalLevel.low:
      return _lowColor;
  }
}

double _stepsToKm(int steps) => steps * 0.00076;

String _weekdayFull(DateTime date) {
  const names = [
    'Thứ Hai',
    'Thứ Ba',
    'Thứ Tư',
    'Thứ Năm',
    'Thứ Sáu',
    'Thứ Bảy',
    'Chủ Nhật',
  ];
  return names[date.weekday - 1];
}

String _formatDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/'
    '${date.month.toString().padLeft(2, '0')}/'
    '${date.year}';

String _formatShortDate(DateTime date) =>
    '${date.day}/${date.month}/${date.year}';

String _compactNumber(int value) {
  if (value < 1000) return '$value';
  final k = value / 1000;
  return '${k.toStringAsFixed(k >= 10 ? 0 : 1)}k';
}

String _formatNumber(int value) {
  final digits = value.toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
    buffer.write(digits[i]);
  }
  return buffer.toString();
}

class ChartScreen extends StatefulWidget {
  const ChartScreen({super.key, this.repository, this.referenceDate});

  final StepRepository? repository;
  final DateTime? referenceDate;

  @override
  State<ChartScreen> createState() => _ChartScreenState();
}

class _ChartScreenState extends State<ChartScreen> {
  int _selectedDays = 7;
  List<DailySteps> _records = const [];
  bool _loading = true;
  Object? _error;
  int _requestId = 0;
  int _goal = 8000;
  late DateTime _today;
  late DateTime _endDate;

  bool get _canGoNext => _endDate.isBefore(_today);

  bool get _isDayMode => _selectedDays == 1;

  void _goToday() {
    setState(() => _endDate = _today);
    _load();
  }

  StepRepository? _effectiveRepo() {
    if (widget.repository != null) return widget.repository;
    try {
      return Provider.of<StepRepository>(context, listen: false);
    } catch (_) {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    _today = StatsCalculator.dateOnly(DateTime.now());
    _endDate = StatsCalculator.dateOnly(widget.referenceDate ?? DateTime.now());
    if (widget.repository != null) {
      _load();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load();
      });
    }
  }

  @override
  void didUpdateWidget(covariant ChartScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository != widget.repository ||
        oldWidget.referenceDate != widget.referenceDate) {
      if (widget.referenceDate != null) {
        _endDate = StatsCalculator.dateOnly(widget.referenceDate!);
      }
      _load();
    }
  }

  Future<void> _load() async {
    final request = ++_requestId;
    final end = _endDate;
    final start = StatsCalculator.startDateFor(end, _selectedDays);
    final repo = _effectiveRepo();
    setState(() {
      _loading = repo != null;
      _error = null;
      _records = const [];
    });
    if (repo == null) return;
    try {
      final history = await repo.getRange(start, end);
      final goal = await repo.getGoal();
      StatsCalculator.calculate(
        records: history,
        numberOfDays: _selectedDays,
        dailyGoal: goal,
        referenceDate: end,
      );
      if (!mounted || request != _requestId) return;
      setState(() {
        _records = history;
        _goal = goal;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || request != _requestId) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  void _changeDays(int days) {
    if (days == _selectedDays) return;
    setState(() => _selectedDays = days);
    _load();
  }

  void _prevPeriod() {
    setState(() {
      _endDate = StatsCalculator.dateOnly(
        DateTime(_endDate.year, _endDate.month, _endDate.day - _selectedDays),
      );
    });
    _load();
  }

  void _nextPeriod() {
    if (!_canGoNext) return;
    final next = StatsCalculator.dateOnly(
      DateTime(_endDate.year, _endDate.month, _endDate.day + _selectedDays),
    );
    setState(() => _endDate = next.isAfter(_today) ? _today : next);
    _load();
  }

  Future<void> _pickEndDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _endDate,
      firstDate: DateTime(2020),
      lastDate: _today,
      locale: const Locale('vi'),
      helpText: _isDayMode
          ? 'Chọn ngày muốn xem'
          : 'Chọn ngày kết thúc $_selectedDays ngày',
      cancelText: 'Hủy',
      confirmText: 'Xem',
      initialEntryMode: DatePickerEntryMode.calendarOnly,
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(
                primary: StepFlowTheme.primary,
                onPrimary: Colors.white,
                surface: Colors.white,
              ),
          datePickerTheme: DatePickerThemeData(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            headerBackgroundColor: StepFlowTheme.primarySoft,
            headerForegroundColor: StepFlowTheme.textPrimary,
            todayForegroundColor:
                WidgetStateProperty.all(StepFlowTheme.primaryDark),
            todayBorder: const BorderSide(color: StepFlowTheme.primary),
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null && mounted) {
      setState(() => _endDate = StatsCalculator.dateOnly(picked));
      _load();
    }
  }

  @override
  void dispose() {
    _requestId++;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: StepFlowTheme.background,
      appBar: AppBar(
        backgroundColor: StepFlowTheme.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text(
          'Thống kê',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: StepFlowTheme.textPrimary,
            fontSize: 18,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Tải lại',
            onPressed: _loading || _effectiveRepo() == null ? null : _load,
            icon: const Icon(Icons.refresh_rounded,
                color: StepFlowTheme.textSecondary),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          color: StepFlowTheme.primary,
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            children: [
              _buildDateNavigator(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                child: _buildPeriodSelector(),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                child: _buildContent(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDateNavigator() {
    final startDate = StatsCalculator.startDateFor(_endDate, _selectedDays);
    return Container(
      color: StepFlowTheme.surface,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Row(
        children: [
          _NavArrow(icon: Icons.chevron_left_rounded, onTap: _prevPeriod),
          const SizedBox(width: 8),
          Expanded(
            child: GestureDetector(
              onTap: _pickEndDate,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: StepFlowTheme.primarySoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.calendar_month_rounded,
                      size: 16,
                      color: StepFlowTheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          _isDayMode
                              ? '${_weekdayFull(_endDate)}, ${_formatDate(_endDate)}'
                              : '${_formatShortDate(startDate)} – ${_formatShortDate(_endDate)}',
                          maxLines: 1,
                          softWrap: false,
                          style: const TextStyle(
                            color: StepFlowTheme.primary,
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_endDate != _today) ...[
            const SizedBox(width: 8),
            GestureDetector(
              onTap: _goToday,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                child: Text(
                  'Hôm nay',
                  style: TextStyle(
                    color: StepFlowTheme.primary,
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(width: 8),
          _NavArrow(
            icon: Icons.chevron_right_rounded,
            onTap: _canGoNext ? _nextPeriod : null,
          ),
        ],
      ),
    );
  }

  Widget _buildPeriodSelector() {
    return Row(
      children: [
        _PeriodTab(
          label: 'Ngày',
          selected: _selectedDays == 1,
          onTap: () => _changeDays(1),
        ),
        const SizedBox(width: 10),
        _PeriodTab(
          label: '7 ngày',
          selected: _selectedDays == 7,
          onTap: () => _changeDays(7),
        ),
        const SizedBox(width: 10),
        _PeriodTab(
          label: '30 ngày',
          selected: _selectedDays == 30,
          onTap: () => _changeDays(30),
        ),
      ],
    );
  }

  Widget _buildContent(BuildContext context) {
    if (_effectiveRepo() == null) {
      return const _InfoPanel(
        icon: Icons.storage_outlined,
        title: 'Chưa kết nối dữ liệu bước chân',
        detail: 'Màn hình cần StepRepository từ app.dart hoặc controller.',
      );
    }
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 80),
        child: Center(child: CircularProgressIndicator(color: StepFlowTheme.primary)),
      );
    }
    if (_error != null) {
      return _ErrorPanel(onRetry: _load);
    }
    return _buildStatistics(context);
  }

  Widget _buildStatistics(BuildContext context) {
    final stats = StatsCalculator.calculate(
      records: _records,
      numberOfDays: _selectedDays,
      dailyGoal: _goal,
      referenceDate: _endDate,
    );
    final distKm = _stepsToKm(stats.totalSteps);
    final goalRate = stats.numberOfDays > 0
        ? (stats.daysReachedGoal / stats.numberOfDays * 100).round()
        : 0;
    final avgPct =
        _goal > 0 ? (stats.averageSteps / _goal * 100).clamp(0, 999).round() : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildStatGrid(stats, distKm, avgPct, goalRate),
        const SizedBox(height: 20),

        if (_isDayMode)
          _buildDayProgressCard(stats)
        else ...[
          _buildChartCard(context, stats),
        ],
      ],
    );
  }

  Widget _buildStatGrid(
      StepStatistics stats, double distKm, int avgPct, int goalRate) {
    final dayLevel = StatsCalculator.classifyGoalLevel(
      steps: stats.totalSteps,
      dailyGoal: _goal,
    );
    final dayBadge = switch (dayLevel) {
      StepGoalLevel.achieved => 'Đạt mục tiêu',
      StepGoalLevel.near => 'Gần đạt',
      StepGoalLevel.low => 'Chưa đạt',
    };
    final remaining = _goal - stats.totalSteps;
    final performanceBadge = goalRate >= 80
        ? 'Tuyệt vời'
        : goalRate >= 50
            ? 'Ổn định'
            : 'Cần cố gắng';
    final performanceColor = goalRate >= 80
        ? StepFlowTheme.primary
        : goalRate >= 50
            ? StepFlowTheme.accentAmber
            : _lowColor;

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _StatCard(
                icon: Icons.directions_walk_rounded,
                iconColor: StepFlowTheme.primary,
                iconBg: StepFlowTheme.primarySoft,
                value: _formatNumber(stats.totalSteps),
                label: _isDayMode
                    ? 'Số bước trong ngày'
                    : 'Tổng bước $_selectedDays ngày',
                badge: _isDayMode ? dayBadge : performanceBadge,
                badgeColor:
                    _isDayMode ? _colorForLevel(dayLevel) : performanceColor,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatCard(
                icon: Icons.autorenew_rounded,
                iconColor: StepFlowTheme.accentBlue,
                iconBg: const Color(0xFFEFF6FF),
                value: _isDayMode
                    ? '$avgPct%'
                    : _formatNumber(stats.averageSteps.round()),
                label:
                    _isDayMode ? 'Hoàn thành mục tiêu' : 'Trung bình / ngày',
                badge: _isDayMode
                    ? (remaining > 0
                        ? 'Còn ${_formatNumber(remaining)}'
                        : 'Đã hoàn thành')
                    : '$avgPct% mục tiêu',
                badgeColor: StepFlowTheme.accentBlue,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _StatCard(
                icon: Icons.emoji_events_rounded,
                iconColor: StepFlowTheme.accentAmber,
                iconBg: const Color(0xFFFFFBEB),
                value: '${stats.daysReachedGoal}/${stats.numberOfDays} ngày',
                label: 'Đạt mục tiêu',
                badge: 'Mục tiêu: ${_compactNumber(_goal)}',
                badgeColor: StepFlowTheme.accentAmber,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatCard(
                icon: Icons.route_rounded,
                iconColor: const Color(0xFF8B5CF6),
                iconBg: const Color(0xFFF5F3FF),
                value: '${distKm.toStringAsFixed(1)} km',
                label: 'Quãng đường đi',
                badge: 'Ước tính',
                badgeColor: const Color(0xFF8B5CF6),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildChartCard(BuildContext context, StepStatistics stats) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: StepFlowTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: StepFlowTheme.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Biểu đồ chi tiết',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: StepFlowTheme.textPrimary,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Chạm vào từng cột để xem chi tiết ngày',
                      style: TextStyle(
                        fontSize: 11,
                        color: StepFlowTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: StepFlowTheme.primarySoft,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'Mục tiêu: ${_compactNumber(_goal)}',
                  style: const TextStyle(
                    color: StepFlowTheme.primary,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(builder: (context, constraints) {
            final chartWidth = math.max(
              constraints.maxWidth,
              stats.days.length * (_selectedDays == 7 ? 43.0 : 28.0) + 65,
            );
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: chartWidth,
                height: 220,
                child: _InteractiveStepsChart(
                  days: stats.days,
                  recordedDates: _records
                      .map((d) => DailySteps.dayOf(d.date))
                      .toSet(),
                  dailyGoal: _goal,
                  goalColor: StepFlowTheme.textSecondary,
                  gridColor: StepFlowTheme.border,
                  labelColor: StepFlowTheme.textSecondary,
                ),
              ),
            );
          }),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              _LegendDot(color: _achievedColor, label: 'Đạt mục tiêu'),
              _LegendDot(color: _nearColor, label: 'Gần đạt'),
              _LegendDot(color: _lowColor, label: 'Chưa đạt'),
              _LegendDash(
                color: StepFlowTheme.textSecondary,
                label: 'Mục tiêu ${_compactNumber(_goal)}',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDayProgressCard(StepStatistics stats) {
    final steps = stats.totalSteps;
    final progress = _goal > 0 ? (steps / _goal).clamp(0.0, 1.0) : 0.0;
    final level =
        StatsCalculator.classifyGoalLevel(steps: steps, dailyGoal: _goal);
    final color = _colorForLevel(level);
    final remaining = _goal - steps;
    final message = _records.isEmpty
        ? 'Chưa có dữ liệu bước chân cho ngày này'
        : remaining > 0
            ? 'Còn ${_formatNumber(remaining)} bước nữa để đạt mục tiêu'
            : remaining == 0
                ? 'Vừa đủ mục tiêu, tuyệt vời!'
                : 'Vượt mục tiêu ${_formatNumber(-remaining)} bước';

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: StepFlowTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: StepFlowTheme.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
      child: Column(
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Tiến độ trong ngày',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: StepFlowTheme.textPrimary,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: StepFlowTheme.primarySoft,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'Mục tiêu: ${_compactNumber(_goal)}',
                  style: const TextStyle(
                    color: StepFlowTheme.primary,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: 170,
            height: 170,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CircularProgressIndicator(
                  value: progress,
                  strokeWidth: 14,
                  strokeCap: StrokeCap.round,
                  backgroundColor: StepFlowTheme.border,
                  color: color,
                ),
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _formatNumber(steps),
                        style: const TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                          color: StepFlowTheme.textPrimary,
                        ),
                      ),
                      const Text(
                        'bước',
                        style: TextStyle(
                          fontSize: 13,
                          color: StepFlowTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: _records.isEmpty ? StepFlowTheme.textSecondary : color,
            ),
          ),
        ],
      ),
    );
  }
}

class _NavArrow extends StatelessWidget {
  const _NavArrow({required this.icon, this.onTap});
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: enabled ? StepFlowTheme.surface : const Color(0xFFF3F4F6),
          shape: BoxShape.circle,
          border: Border.all(color: StepFlowTheme.border),
        ),
        child: Icon(
          icon,
          size: 22,
          color: enabled
              ? StepFlowTheme.textPrimary
              : StepFlowTheme.textSecondary.withValues(alpha: 0.4),
        ),
      ),
    );
  }
}

class _PeriodTab extends StatelessWidget {
  const _PeriodTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? StepFlowTheme.primary : StepFlowTheme.surface,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(
            color: selected ? StepFlowTheme.primary : StepFlowTheme.border,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: StepFlowTheme.primary.withValues(alpha: 0.28),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  )
                ]
              : [],
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : StepFlowTheme.textSecondary,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.value,
    required this.label,
    required this.badge,
    required this.badgeColor,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String value;
  final String label;
  final String badge;
  final Color badgeColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: StepFlowTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: StepFlowTheme.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: iconColor, size: 19),
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(
                color: StepFlowTheme.textPrimary,
                fontSize: 20,
                fontWeight: FontWeight.bold,
                letterSpacing: -0.5,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              color: StepFlowTheme.textSecondary,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: badgeColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              badge,
              style: TextStyle(
                color: badgeColor,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
                fontSize: 11, color: StepFlowTheme.textSecondary),
          ),
        ],
      );
}

class _LegendDash extends StatelessWidget {
  const _LegendDash({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 14, height: 2, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
                fontSize: 11, color: StepFlowTheme.textSecondary),
          ),
        ],
      );
}

class _InfoPanel extends StatelessWidget {
  const _InfoPanel({
    required this.icon,
    required this.title,
    required this.detail,
  });
  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
      decoration: BoxDecoration(
        color: StepFlowTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: StepFlowTheme.border),
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: const BoxDecoration(
              color: StepFlowTheme.primarySoft,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 28, color: StepFlowTheme.primary),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              color: StepFlowTheme.textPrimary,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            detail,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: StepFlowTheme.textSecondary,
              fontSize: 13,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Column(
        children: [
          const Icon(Icons.error_outline_rounded, size: 44, color: _lowColor),
          const SizedBox(height: 12),
          const Text(
            'Không tải được dữ liệu',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: StepFlowTheme.textPrimary,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Kiểm tra kho dữ liệu rồi thử lại.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: StepFlowTheme.textSecondary,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Thử lại'),
            style: ElevatedButton.styleFrom(
              backgroundColor: _lowColor,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InteractiveStepsChart extends StatefulWidget {
  const _InteractiveStepsChart({
    required this.days,
    required this.recordedDates,
    required this.dailyGoal,
    required this.goalColor,
    required this.gridColor,
    required this.labelColor,
  });

  final List<DailySteps> days;
  final Set<DateTime> recordedDates;
  final int dailyGoal;
  final Color goalColor;
  final Color gridColor;
  final Color labelColor;

  @override
  State<_InteractiveStepsChart> createState() => _InteractiveStepsChartState();
}

class _InteractiveStepsChartState extends State<_InteractiveStepsChart> {
  int? _tappedIndex;
  int? _hoveredIndex;
  int? get _activeIndex => _hoveredIndex ?? _tappedIndex;

  @override
  void didUpdateWidget(covariant _InteractiveStepsChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.days != widget.days ||
        oldWidget.dailyGoal != widget.dailyGoal) {
      _tappedIndex = null;
      _hoveredIndex = null;
    }
  }

  int? _indexAt(Offset localPosition, Size size) {
    const left = 57.0;
    const right = 12.0;
    const top = 12.0;
    const bottom = 34.0;
    final graphWidth = size.width - left - right;
    if (widget.days.isEmpty ||
        graphWidth <= 0 ||
        localPosition.dx < left ||
        localPosition.dx >= size.width - right ||
        localPosition.dy < top ||
        localPosition.dy > size.height - bottom) {
      return null;
    }
    final ratio = (localPosition.dx - left) / graphWidth;
    return math.max(
        0,
        math.min(
          widget.days.length - 1,
          (ratio * widget.days.length).floor(),
        ));
  }

  void _onHover(PointerHoverEvent event, Size size) {
    final index = _indexAt(event.localPosition, size);
    if (index != _hoveredIndex) setState(() => _hoveredIndex = index);
  }

  void _onTap(TapDownDetails details, Size size) {
    final index = _indexAt(details.localPosition, size);
    setState(() {
      _tappedIndex = (index == _tappedIndex) ? null : index;
      _hoveredIndex = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final size = Size(constraints.maxWidth, constraints.maxHeight);
      final active = _activeIndex;
      final graphWidth = size.width - 57.0 - 12.0;
      final cellWidth =
          widget.days.isEmpty ? 0.0 : graphWidth / widget.days.length;
      final center =
          active == null ? 0.0 : 57.0 + cellWidth * (active + 0.5);
      const tooltipWidth = 190.0;
      final tooltipX = math.max(
        4.0,
        math.min(
            center - tooltipWidth / 2, size.width - tooltipWidth - 4.0),
      );

      return MouseRegion(
        onHover: (event) => _onHover(event, size),
        onExit: (_) {
          if (_hoveredIndex != null) setState(() => _hoveredIndex = null);
        },
        child: GestureDetector(
          key: const Key('step-chart-interactive'),
          behavior: HitTestBehavior.opaque,
          onTapDown: (details) => _onTap(details, size),
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _StepsChartPainter(
                    days: widget.days,
                    dailyGoal: widget.dailyGoal,
                    goalColor: widget.goalColor,
                    gridColor: widget.gridColor,
                    labelColor: widget.labelColor,
                    selectedIndex: active,
                  ),
                ),
              ),
              if (active != null)
                Positioned(
                  left: tooltipX,
                  top: 4,
                  width: tooltipWidth,
                  child: IgnorePointer(
                    child: _ChartTooltip(
                      day: widget.days[active],
                      dailyGoal: widget.dailyGoal,
                      recordedDates: widget.recordedDates,
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    });
  }
}

class _ChartTooltip extends StatelessWidget {
  const _ChartTooltip({
    required this.day,
    required this.dailyGoal,
    required this.recordedDates,
  });

  final DailySteps day;
  final int dailyGoal;
  final Set<DateTime> recordedDates;

  @override
  Widget build(BuildContext context) {
    final recorded = recordedDates.contains(DailySteps.dayOf(day.date));
    final level = StatsCalculator.classifyGoalLevel(
        steps: day.steps, dailyGoal: dailyGoal);
    final accent = _colorForLevel(level);
    final percent = (day.steps / dailyGoal * 100).round();
    final statusText = !recorded
        ? 'Chưa ghi nhận'
        : switch (level) {
            StepGoalLevel.achieved => 'Đã đạt mục tiêu ✓',
            StepGoalLevel.near => 'Gần đạt mục tiêu',
            StepGoalLevel.low => 'Mức vận động thấp',
          };

    return Material(
      key: const Key('step-chart-tooltip'),
      elevation: 6,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: StepFlowTheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: accent.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [
              Container(
                width: 8,
                height: 8,
                decoration:
                    BoxDecoration(color: accent, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Text(
                _formatDate(day.date),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                  color: StepFlowTheme.textPrimary,
                ),
              ),
            ]),
            const SizedBox(height: 7),
            Text(
              _formatNumber(day.steps),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 20,
                color: accent,
              ),
            ),
            const Text(
              'bước chân',
              style: TextStyle(
                  fontSize: 10, color: StepFlowTheme.textSecondary),
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: (day.steps / dailyGoal).clamp(0.0, 1.0),
                minHeight: 6,
                backgroundColor: accent.withValues(alpha: 0.12),
                valueColor: AlwaysStoppedAnimation<Color>(accent),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '$percent%',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
                Text(
                  statusText,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StepsChartPainter extends CustomPainter {
  _StepsChartPainter({
    required this.days,
    required this.dailyGoal,
    required this.goalColor,
    required this.gridColor,
    required this.labelColor,
    required this.selectedIndex,
  });

  final List<DailySteps> days;
  final int dailyGoal;
  final Color goalColor;
  final Color gridColor;
  final Color labelColor;
  final int? selectedIndex;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 57.0;
    const right = 12.0;
    const top = 12.0;
    const bottom = 34.0;
    final graph = Rect.fromLTRB(
      left,
      top,
      size.width - right,
      size.height - bottom,
    );
    if (days.isEmpty || graph.width <= 0 || graph.height <= 0) return;

    final highest = days.fold<int>(
        dailyGoal, (value, day) => math.max(value, day.steps));
    final upperBound = math.max(1.0, highest * 1.15);

    final gridPen = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var tick = 0; tick <= 4; tick++) {
      final y = graph.bottom - graph.height * tick / 4;
      canvas.drawLine(Offset(graph.left, y), Offset(graph.right, y), gridPen);
      _paintLabel(
        canvas,
        _compactNumber((upperBound * tick / 4).round()),
        Offset(0, y - 7),
        width: left - 9,
        align: TextAlign.right,
      );
    }

    final cellWidth = graph.width / days.length;

    if (selectedIndex != null &&
        selectedIndex! >= 0 &&
        selectedIndex! < days.length) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            graph.left + cellWidth * selectedIndex! + 2,
            graph.top,
            math.max(1.0, cellWidth - 4),
            graph.height,
          ),
          const Radius.circular(6),
        ),
        Paint()
          ..color = _colorForLevel(
            StatsCalculator.classifyGoalLevel(
              steps: days[selectedIndex!].steps,
              dailyGoal: dailyGoal,
            ),
          ).withValues(alpha: 0.12),
      );
    }

    final barWidth = math.min(24.0, cellWidth * .60);
    for (var index = 0; index < days.length; index++) {
      final day = days[index];
      final centerX = graph.left + cellWidth * (index + .5);
      final height = graph.height * day.steps / upperBound;
      final barPen = Paint()
        ..color = _colorForLevel(
          StatsCalculator.classifyGoalLevel(
            steps: day.steps,
            dailyGoal: dailyGoal,
          ),
        );
      if (height > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              centerX - barWidth / 2,
              graph.bottom - height,
              barWidth,
              height,
            ),
            const Radius.circular(4),
          ),
          barPen,
        );
      } else {
        canvas.drawCircle(
          Offset(centerX, graph.bottom - 3),
          math.min(3.5, cellWidth * 0.18),
          barPen,
        );
      }
      if (days.length <= 7 || index % 5 == 0 || index == days.length - 1) {
        _paintLabel(
          canvas,
          '${day.date.day}/${day.date.month}',
          Offset(centerX - cellWidth / 2, graph.bottom + 10),
          width: cellWidth,
          align: TextAlign.center,
        );
      }
    }

    final goalY = graph.bottom - graph.height * dailyGoal / upperBound;
    final goalPen = Paint()
      ..color = goalColor
      ..strokeWidth = 2;
    for (var x = graph.left; x < graph.right; x += 12) {
      canvas.drawLine(
        Offset(x, goalY),
        Offset(math.min(x + 6, graph.right), goalY),
        goalPen,
      );
    }
  }

  void _paintLabel(
    Canvas canvas,
    String value,
    Offset offset, {
    required double width,
    required TextAlign align,
  }) {
    final text = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(color: labelColor, fontSize: 10),
      ),
      textAlign: align,
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout(minWidth: width, maxWidth: width);
    text.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _StepsChartPainter oldDelegate) {
    if (selectedIndex != oldDelegate.selectedIndex ||
        dailyGoal != oldDelegate.dailyGoal ||
        goalColor != oldDelegate.goalColor ||
        gridColor != oldDelegate.gridColor ||
        labelColor != oldDelegate.labelColor ||
        days.length != oldDelegate.days.length) {
      return true;
    }
    for (var i = 0; i < days.length; i++) {
      if (days[i].date != oldDelegate.days[i].date ||
          days[i].steps != oldDelegate.days[i].steps) {
        return true;
      }
    }
    return false;
  }
}
