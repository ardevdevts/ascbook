import 'dart:async';

import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart' hide CornerRounding, RoundedPolygon;

import '../../core/app_back_button.dart';
import '../../core/app_icons.dart';
import '../../core/performance_monitor.dart';
import '../../l10n/strings.dart';
import '../library/library_location.dart';
import 'settings_widgets.dart';

/// Live resource usage and performance counters for the running app.
class DebugScreen extends StatefulWidget {
  const DebugScreen({super.key});

  @override
  State<DebugScreen> createState() => _DebugScreenState();
}

class _DebugScreenState extends State<DebugScreen> {
  Timer? _timer;
  late PerformanceSnapshot _snapshot;

  PerformanceMonitor get _monitor => PerformanceMonitor.instance;

  @override
  void initState() {
    super.initState();
    _monitor.start();
    _snapshot = _monitor.snapshot();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _snapshot = _monitor.snapshot());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _monitor.stop();
    super.dispose();
  }

  void _reset() {
    _monitor.reset();
    setState(() => _snapshot = _monitor.snapshot());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final snapshot = _snapshot;
    return Scaffold(
      appBar: M3EAppBar.top(
        leading: const AppBackButton(),
        title: const Text(AppStrings.debugScreenTitle),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 4, right: 4, bottom: 12),
                child: Text(
                  AppStrings.debugDescription,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontSize: 12.5,
                    height: 1.35,
                  ),
                ),
              ),
              SettingsPanel(
                children: [
                  _MetricRow(
                    icon: AppIcons.memory,
                    label: AppStrings.debugMemoryLabel,
                    value: formatStorageBytes(snapshot.rssBytes),
                    subtitle: AppStrings.debugPeakMemory(
                      formatStorageBytes(snapshot.peakRssBytes),
                    ),
                  ),
                  _hairline(scheme),
                  _MetricRow(
                    icon: AppIcons.processor,
                    label: AppStrings.debugCpuLabel,
                    value: snapshot.cpuPercent == null
                        ? AppStrings.notAvailable
                        : '${snapshot.cpuPercent}%',
                    subtitle: AppStrings.debugCpuDescription,
                  ),
                  _hairline(scheme),
                  _MetricRow(
                    icon: AppIcons.clock,
                    label: AppStrings.debugUptimeLabel,
                    value: _formatUptime(snapshot.uptime),
                    subtitle: AppStrings.debugUptimeDescription,
                  ),
                  _hairline(scheme),
                  _MetricRow(
                    icon: AppIcons.graph,
                    label: AppStrings.debugFrameRateLabel,
                    value: snapshot.frameCount == 0
                        ? AppStrings.notAvailable
                        : '${snapshot.averageFps.toStringAsFixed(1)} fps',
                    subtitle: snapshot.frameCount == 0
                        ? AppStrings.debugFrameRateWaiting
                        : AppStrings.debugFrameTimes(
                            snapshot.averageFrameMs.toStringAsFixed(1),
                            snapshot.maxFrameMs.toStringAsFixed(1),
                          ),
                  ),
                  _hairline(scheme),
                  _MetricRow(
                    icon: AppIcons.warning,
                    label: AppStrings.debugJankLabel,
                    value: '${snapshot.jankyFrames}',
                    subtitle: AppStrings.debugJankDescription,
                  ),
                ],
              ),
              const SizedBox(height: 24),
              M3EButton.icon(style: M3EButtonStyle.outlined, 
                onPressed: _reset,
                icon: const Icon(AppIcons.rotate, size: 18),
                label: const Text(AppStrings.debugResetButton),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _hairline(ColorScheme scheme) => Divider(
    height: 0.6,
    thickness: 0.6,
    indent: 16,
    color: scheme.outlineVariant,
  );

  static String _formatUptime(Duration uptime) {
    final days = uptime.inDays;
    final hours = uptime.inHours.remainder(24);
    final minutes = uptime.inMinutes.remainder(60);
    final seconds = uptime.inSeconds.remainder(60);
    final parts = <String>[];
    if (days > 0) parts.add('${days}d');
    if (hours > 0 || days > 0) parts.add('${hours}h');
    if (minutes > 0 || hours > 0 || days > 0) parts.add('${minutes}m');
    parts.add('${seconds}s');
    return parts.join(' ');
  }
}

class _MetricRow extends StatelessWidget {
  const _MetricRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.subtitle,
  });

  final IconData icon;
  final String label;
  final String value;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Icon(icon, size: 20, color: scheme.onSurfaceVariant),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontSize: 12.5,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              value,
              style: theme.textTheme.labelLarge?.copyWith(
                color: scheme.primary,
                fontSize: 15,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
