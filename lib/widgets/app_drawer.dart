import 'package:flutter/material.dart';

import '../l10n/strings.g.dart';
import '../models/alarm_set.dart';
import '../models/location_alarm.dart';
import '../screens/about_screen.dart';
import '../screens/reliability_screen.dart';
import '../screens/settings_screen.dart';
import '../services/alarm_set_service.dart';

class AppDrawer extends StatelessWidget {
  const AppDrawer({
    super.key,
    this.alarms = const [],
    this.alarmSets = const [],
    this.onAlarmSetToggle,
    this.onLoadAlarms,
  });

  final List<LocationAlarm> alarms;

  /// Sets discovered as JSON files. Empty until the user adds one.
  final List<AlarmSet> alarmSets;

  /// Called when a set switch flips. Return true if the change stuck so the
  /// drawer can keep the new state; false leaves the switch where it was.
  final Future<bool> Function(AlarmSet set, bool enable)? onAlarmSetToggle;

  /// Opens Load Alarms: a URL or a local JSON file, saved into the alarm-sets folder.
  final Future<void> Function()? onLoadAlarms;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = S.of(context);
    return Drawer(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
              child: Row(
                children: [
                  // The same mark as the About screen's, at drawer size.
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.location_on, color: scheme.onPrimary),
                  ),
                  const SizedBox(width: 14),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        text.appTitle,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      Text(
                        text.appTagline,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: ListTile(
                iconColor: scheme.primary,
                leading: const Icon(Icons.download_outlined),
                title: const Text('Load Alarms'),
                subtitle: const Text('Web address or JSON file'),
                onTap: onLoadAlarms == null
                    ? null
                    : () {
                        Navigator.of(context).pop();
                        onLoadAlarms!();
                      },
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: ListTile(
                iconColor: scheme.primary,
                leading: const Icon(Icons.health_and_safety_outlined),
                title: Text(text.drawerReliability),
                subtitle: Text(text.drawerReliabilitySubtitle),
                onTap: () {
                  Navigator.of(context).pop();
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const ReliabilityScreen()),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: ListTile(
                iconColor: scheme.primary,
                leading: const Icon(Icons.settings_outlined),
                title: Text(text.drawerSettings),
                onTap: () {
                  Navigator.of(context).pop();
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SettingsScreen()),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: ListTile(
                iconColor: scheme.primary,
                leading: const Icon(Icons.info_outline),
                title: Text(text.drawerAbout),
                onTap: () {
                  Navigator.of(context).pop();
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const AboutScreen()),
                  );
                },
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 4),
              child: Text(
                'Alarm sets',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  if (alarmSets.isEmpty)
                    ListTile(
                      title: const Text('No alarm sets'),
                      subtitle: const Text(
                        'Use Load Alarms to add a JSON file or web address.',
                      ),
                      enabled: false,
                    ),
                  for (final set in alarmSets)
                    _AlarmSetSwitch(
                      set: set,
                      alarms: alarms,
                      onToggle: onAlarmSetToggle,
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                text.mapAttribution,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AlarmSetSwitch extends StatefulWidget {
  const _AlarmSetSwitch({
    required this.set,
    required this.alarms,
    required this.onToggle,
  });

  final AlarmSet set;
  final List<LocationAlarm> alarms;
  final Future<bool> Function(AlarmSet set, bool enable)? onToggle;

  @override
  State<_AlarmSetSwitch> createState() => _AlarmSetSwitchState();
}

class _AlarmSetSwitchState extends State<_AlarmSetSwitch> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final set = widget.set;
    final enabled = AlarmSetService.isEnabled(widget.alarms, set);
    final radii = set.places.map((place) => place.radiusMeters).toSet();
    final radius = radii.length == 1 ? ' · ${radii.single.round()} m' : '';
    final count = set.places.length == 1 ? '1 place' : '${set.places.length} places';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: SwitchListTile(
        secondary: Icon(
          Icons.layers_outlined,
          color: Theme.of(context).colorScheme.primary,
        ),
        title: Text(set.title),
        subtitle: Text('$count$radius'),
        value: enabled,
        onChanged: (_busy || widget.onToggle == null)
            ? null
            : (value) async {
                setState(() => _busy = true);
                try {
                  await widget.onToggle!(set, value);
                } finally {
                  if (mounted) setState(() => _busy = false);
                }
              },
      ),
    );
  }
}
