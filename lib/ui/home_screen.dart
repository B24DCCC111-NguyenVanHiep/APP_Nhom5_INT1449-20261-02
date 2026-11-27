import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../logic/auth_controller.dart';
import '../logic/steps_controller.dart';
import 'formatters.dart';
import 'goal_screen.dart';
import 'stepflow_theme.dart';
import 'strings.dart';
import 'widgets/state_views.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, this.onOpenStats});

  final VoidCallback? onOpenStats;

  Future<void> _toggleWalking(BuildContext context, StepsController sc) async {
    final messenger = ScaffoldMessenger.of(context);
    if (sc.isWalking) {
      final added = await sc.stopAndSaveWalkingSession();
      final failed = sc.saveErrorMessage != null;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            failed
                ? AppStrings.errorSave
                : AppStrings.sessionStopped(
                    StepFlowTheme.formatDots(added),
                    StepFlowTheme.formatDots(sc.todaySteps),
                  ),
          ),
          backgroundColor:
              failed ? Colors.orange.shade800 : StepFlowTheme.primaryDark,
        ),
      );
      return;
    }

    final started = await sc.startWalkingSession();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          started
              ? AppStrings.sessionStarted
              : AppStrings.sessionNeedPermission,
        ),
        backgroundColor:
            started ? StepFlowTheme.primaryDark : Colors.orange.shade800,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _openGoalScreen(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final sc = context.read<StepsController>();
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const GoalScreen()),
    );
    if (saved != true) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          AppStrings.goalSavedSnack(StepFlowTheme.formatDots(sc.goal)),
        ),
        backgroundColor: StepFlowTheme.primaryDark,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sc = context.watch<StepsController>();
    if (sc.status == StepsStatus.loading) {
      return const Scaffold(body: SafeArea(child: LoadingView()));
    }
    if (sc.status == StepsStatus.error) {
      return Scaffold(
        body: SafeArea(
          child: ErrorView(
            message: sc.errorMessage ?? AppStrings.errorGeneric,
            actionLabel: AppStrings.retry,
            onAction: sc.retry,
          ),
        ),
      );
    }

    AuthController? authCtrl;
    try {
      authCtrl = context.watch<AuthController>();
    } catch (_) {}

    final userName = (authCtrl?.user?.name.isNotEmpty ?? false)
        ? authCtrl!.user!.name
        : 'Bạn';
    final now = DateTime.now();
    final dateLabel = AppStrings.todayDate(now.day, now.month, now.year);
    final greeting = greetingFor(now.hour);

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: sc.retry,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: StepFlowTheme.primarySoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.directions_walk_rounded,
                      color: StepFlowTheme.primary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'StepFlow',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: StepFlowTheme.textPrimary,
                        ),
                      ),
                      Text(
                        'HÀNH TRÌNH MỖI BƯỚC',
                        style: TextStyle(
                          fontSize: 9,
                          letterSpacing: 1.1,
                          color: StepFlowTheme.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: sc.retry,
                    icon: const Icon(Icons.refresh_rounded),
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white,
                      side: const BorderSide(color: StepFlowTheme.border),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const Icon(Icons.calendar_today_outlined,
                      size: 13, color: StepFlowTheme.textSecondary),
                  const SizedBox(width: 6),
                  Text(
                    dateLabel,
                    style: const TextStyle(
                      fontSize: 12,
                      color: StepFlowTheme.textSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '$greeting, $userName 👋',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: StepFlowTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 16),

              if (sc.status == StepsStatus.noPermission)
                _buildPermissionBanner(sc),

              if (sc.saveErrorMessage != null) ...[
                InlineErrorBanner(message: sc.saveErrorMessage!),
                const SizedBox(height: 14),
              ],

              if (sc.isEmptyToday)
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: StepFlowTheme.border),
                  ),
                  child: const EmptyView(
                    message: AppStrings.emptyTitle,
                    hint: AppStrings.emptyHint,
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: StepFlowTheme.border),
                  ),
                  child: Column(
                    children: [
                      Semantics(
                        label: AppStrings.ringSemantics(
                          StepFlowTheme.formatDots(sc.todaySteps),
                          sc.percent,
                          StepFlowTheme.formatDots(sc.goal),
                        ),
                        excludeSemantics: true,
                        child: SizedBox(
                        width: 210,
                        height: 210,
                        child: CustomPaint(
                          painter: _StepRingPainter(progress: sc.progress),
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.directions_walk_rounded,
                                  color: StepFlowTheme.primary,
                                  size: 22,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  StepFlowTheme.formatDots(sc.todaySteps),
                                  style: const TextStyle(
                                    fontSize: 34,
                                    fontWeight: FontWeight.w800,
                                    color: StepFlowTheme.textPrimary,
                                  ),
                                ),
                                const Text(
                                  AppStrings.stepsUnit,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: StepFlowTheme.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: StepFlowTheme.primarySoft,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    AppStrings.percentOfGoal(sc.percent),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: StepFlowTheme.primaryDark,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: StepFlowTheme.border),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.flag_rounded,
                            size: 18, color: StepFlowTheme.primary),
                        const SizedBox(width: 8),
                        Text(
                          AppStrings.goalLabel(
                            StepFlowTheme.formatDots(sc.goal),
                          ),
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: () => _openGoalScreen(context),
                          style: TextButton.styleFrom(
                            minimumSize: const Size(48, 48),
                            foregroundColor: StepFlowTheme.primaryDark,
                          ),
                          icon: const Icon(Icons.edit_outlined, size: 15),
                          label: const Text(
                            AppStrings.changeGoal,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      sc.remainingSteps > 0
                          ? AppStrings.goalRemaining(
                              StepFlowTheme.formatDots(sc.remainingSteps),
                            )
                          : AppStrings.goalDoneBanner,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12,
                        color: StepFlowTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              Row(
                children: [
                  Expanded(
                    child: _MetricBox(
                      icon: Icons.place_outlined,
                      iconColor: StepFlowTheme.accentBlue,
                      value: sc.estimatedKm
                          .toStringAsFixed(1)
                          .replaceAll('.', ','),
                      label: AppStrings.kmLabel.toUpperCase(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _MetricBox(
                      icon: Icons.local_fire_department_outlined,
                      iconColor: StepFlowTheme.accentAmber,
                      value: '${sc.estimatedKcal.round()}',
                      label: AppStrings.kcalLabel.toUpperCase(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _MetricBox(
                      icon: Icons.timer_outlined,
                      iconColor: StepFlowTheme.primary,
                      value: '${sc.estimatedMinutes}',
                      label: AppStrings.minutesLabel.toUpperCase(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: sc.isWalking
                        ? [const Color(0xFF0F766E), const Color(0xFF115E59)]
                        : [const Color(0xFF10B981), const Color(0xFF059669)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            sc.isWalking
                                ? AppStrings.walkingTitle
                                : AppStrings.idleTitle,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            sc.isWalking
                                ? AppStrings.walkingSession(
                                    StepFlowTheme.formatDots(sc.sessionSteps),
                                  )
                                : AppStrings.idleHint,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: sc.isWalking
                            ? const Color(0xFFFEF2F2)
                            : Colors.white,
                        foregroundColor: sc.isWalking
                            ? Colors.red.shade700
                            : StepFlowTheme.primaryDark,
                        minimumSize: const Size(48, 48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () => _toggleWalking(context, sc),
                      icon: Icon(
                        sc.isWalking
                            ? Icons.stop_circle_rounded
                            : Icons.play_arrow_rounded,
                        size: 20,
                      ),
                      label: Text(
                        sc.isWalking
                            ? AppStrings.stopButton
                            : AppStrings.startButton,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              if (sc.isDemoMode) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: StepFlowTheme.primarySoft,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: StepFlowTheme.primary.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.science_outlined,
                        color: StepFlowTheme.primaryDark,
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppStrings.demoModeTitle,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                color: StepFlowTheme.primaryDark,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              AppStrings.demoModeHint,
                              style: TextStyle(
                                fontSize: 11,
                                color: StepFlowTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: () => sc.addDemoSteps(1000),
                        style: FilledButton.styleFrom(
                          backgroundColor: StepFlowTheme.primaryDark,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(48, 44),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text(
                          AppStrings.demoAdd1000Button,
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],

              Material(
                color: Colors.white,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: const BorderSide(color: StepFlowTheme.border),
                ),
                child: InkWell(
                  onTap: onOpenStats,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.bar_chart_rounded,
                          color: StepFlowTheme.primary,
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppStrings.chartHintTitle,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                AppStrings.chartHintBody,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: StepFlowTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (onOpenStats != null)
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: StepFlowTheme.textSecondary,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPermissionBanner(StepsController sc) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.amber.shade50,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.amber.shade300),
      ),
      child: Row(
        children: [
          const Icon(Icons.sensors_off, color: Colors.amber),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              AppStrings.noPermissionMessage,
              style: TextStyle(fontSize: 12),
            ),
          ),
          TextButton(
            onPressed: sc.requestPermissionAndStart,
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            child: const Text(AppStrings.grantPermission),
          ),
        ],
      ),
    );
  }
}

class _StepRingPainter extends CustomPainter {
  _StepRingPainter({required this.progress});
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 16.0;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - stroke) / 2;

    final bgPaint = Paint()
      ..color = const Color(0xFFE5E7EB)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    final fgPaint = Paint()
      ..color = StepFlowTheme.primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, bgPaint);
    final sweep = 2 * math.pi * progress.clamp(0.0, 1.0);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      sweep,
      false,
      fgPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _StepRingPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _MetricBox extends StatelessWidget {
  const _MetricBox({
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final Color iconColor;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: StepFlowTheme.border),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 16, color: iconColor),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: StepFlowTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w600,
              color: StepFlowTheme.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
