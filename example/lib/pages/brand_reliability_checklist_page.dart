import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_notification_kit/flutter_notification_kit.dart';

import '../brand_reliability_checklist.dart';

/// Brand reliability checklist (Phase 4).
///
/// Arabic manual steps with English technical terms in a separate chips
/// row. Deep-link buttons are ordered: (a) OEM autostart component
/// (resolve-checked on the platform side), (b) battery optimization
/// settings, (c) App Info, (d) Samsung Never-sleeping-apps deeplink on
/// Samsung only. Transsion and OnePlus skip (a) entirely - their entries
/// lead with the manual walkthrough. When an entry declares per-step
/// destinations, its walkthrough steps are tappable through the same
/// targeted opener as the buttons; a step with no destination shows its
/// documented reason instead of staying silently static. The detected
/// brand's entry comes first. This screen is example code only.
class BrandReliabilityChecklistPage extends StatefulWidget {
  /// Creates the checklist page.
  const BrandReliabilityChecklistPage({super.key, required this.capabilities});

  /// Route name (also reachable by direct push from the health screen).
  static const String routeName = '/device-health/checklist';

  /// Capability service used for the targeted settings buttons.
  final DeviceCapabilityService capabilities;

  @override
  State<BrandReliabilityChecklistPage> createState() =>
      _BrandReliabilityChecklistPageState();
}

class _BrandReliabilityChecklistPageState
    extends State<BrandReliabilityChecklistPage> {
  DeviceBrand? _detectedBrand;
  List<OemDeepLinkAttempt> _lastAttempts = const <OemDeepLinkAttempt>[];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadBrand());
  }

  Future<void> _loadBrand() async {
    try {
      final snapshot = await widget.capabilities.snapshot();
      if (!mounted) {
        return;
      }
      setState(() => _detectedBrand = snapshot.brand);
    } catch (_) {
      // Ordering falls back to the data order.
    }
  }

  Future<void> _open(
    BrandChecklistEntry entry,
    OemSettingsDestination destination,
  ) async {
    setState(() => _busy = true);
    try {
      final attempts = await widget.capabilities.openSettings(destination);
      if (!mounted) {
        return;
      }
      setState(() => _lastAttempts = attempts);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text('Could not open settings.')),
          );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  List<BrandChecklistEntry> get _orderedEntries {
    final detected = _detectedBrand;
    if (detected == null) {
      return brandChecklistEntries;
    }
    return <BrandChecklistEntry>[
      for (final entry in brandChecklistEntries)
        if (entry.brand == detected) entry,
      for (final entry in brandChecklistEntries)
        if (entry.brand != detected) entry,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('قائمة موثوقية الجهاز')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            Text(
              'اتبع خطوات جهازك حتى تصل التذكيرات في موعدها. لا يمكن لأي '
              'تطبيق قراءة حالة البدء التلقائي مباشرة، لذلك هذه الخطوات '
              'يدوية وتحتاج إلى تأكيدك.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            for (final entry in _orderedEntries) ...<Widget>[
              _buildEntry(theme, entry),
              const SizedBox(height: 12),
            ],
            if (_lastAttempts.isNotEmpty) ...<Widget>[
              Text('آخر محاولة فتح', style: theme.textTheme.titleSmall),
              const SizedBox(height: 4),
              for (final attempt in _lastAttempts)
                ListTile(
                  key: Key('checklist-last-attempt-${attempt.step}'),
                  leading: Icon(
                    attempt.launched
                        ? Icons.check_circle_outline
                        : Icons.error_outline,
                  ),
                  title: Text(attempt.step),
                  subtitle: Text(attempt.launched ? 'opened' : 'did not open'),
                ),
            ],
          ],
        ),
      ),
    );
  }

  void _onStepTap(
    BrandChecklistEntry entry,
    OemSettingsDestination? destination,
    String reason,
  ) {
    if (destination != null) {
      unawaited(_open(entry, destination));
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(reason)));
  }

  Widget _buildStep(ThemeData theme, BrandChecklistEntry entry, int index) {
    final text = entry.stepsAr[index];
    if (entry.stepDestinations.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            CircleAvatar(child: Text('${index + 1}')),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
          ],
        ),
      );
    }
    final destination = index < entry.stepDestinations.length
        ? entry.stepDestinations[index]
        : null;
    final reason = index < entry.stepNoTargetReasonsAr.length
        ? entry.stepNoTargetReasonsAr[index]
        : null;
    final brandName = entry.brand.name;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          InkWell(
            key: Key('checklist-step-$brandName-${index + 1}'),
            onTap: _busy
                ? null
                : () => _onStepTap(entry, destination, reason ?? text),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  CircleAvatar(child: Text('${index + 1}')),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(text, style: theme.textTheme.bodyMedium),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    destination == null
                        ? Icons.info_outline
                        : Icons.open_in_new,
                    size: 18,
                  ),
                ],
              ),
            ),
          ),
          if (reason != null) ...<Widget>[
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 46),
              child: Text(
                reason,
                key: Key('checklist-step-reason-$brandName-${index + 1}'),
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEntry(ThemeData theme, BrandChecklistEntry entry) {
    final brandName = entry.brand.name;
    return Card(
      key: Key('checklist-entry-$brandName'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    entry.titleAr,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                if (entry.priority) const Chip(label: Text('Priority')),
                if (entry.researchOnly) ...<Widget>[
                  const SizedBox(width: 6),
                  const Chip(label: Text('Research only')),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final term in entry.termsEn) Chip(label: Text(term)),
              ],
            ),
            const SizedBox(height: 12),
            for (var index = 0; index < entry.stepsAr.length; index++)
              _buildStep(theme, entry, index),
            Wrap(
              spacing: 8,
              children: <Widget>[
                if (entry.hasOemComponent)
                  TextButton(
                    key: Key('checklist-open-oem-$brandName'),
                    onPressed: _busy
                        ? null
                        : () =>
                              _open(entry, OemSettingsDestination.oemAutostart),
                    child: const Text('OEM autostart'),
                  ),
                TextButton(
                  key: Key('checklist-open-battery-$brandName'),
                  onPressed: _busy
                      ? null
                      : () => _open(
                          entry,
                          OemSettingsDestination.batteryOptimization,
                        ),
                  child: const Text('Battery settings'),
                ),
                TextButton(
                  key: Key('checklist-open-appinfo-$brandName'),
                  onPressed: _busy
                      ? null
                      : () => _open(entry, OemSettingsDestination.appInfo),
                  child: const Text('App info'),
                ),
                if (entry.hasSamsungDeeplink)
                  TextButton(
                    key: Key('checklist-open-samsung-$brandName'),
                    onPressed: _busy
                        ? null
                        : () =>
                              _open(entry, OemSettingsDestination.oemAutostart),
                    child: const Text('Never sleeping apps'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
