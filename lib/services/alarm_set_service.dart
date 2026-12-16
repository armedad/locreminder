import '../models/alarm_set.dart';
import '../models/location_alarm.dart';

/// Result of enabling or disabling an alarm set.
class AlarmSetChange {
  const AlarmSetChange({
    required this.alarms,
    required this.added,
    required this.updated,
    required this.removed,
  });

  final List<LocationAlarm> alarms;
  final List<LocationAlarm> added;

  /// Existing alarms whose pin or schedule was brought back in line with the file.
  final List<LocationAlarm> updated;
  final List<LocationAlarm> removed;

  int get changedCount => added.length + updated.length + removed.length;
}

/// Create or delete alarms for one [AlarmSet], matched by exact label.
abstract final class AlarmSetService {
  /// True when every place in [set] is present (exact label match).
  static bool isEnabled(List<LocationAlarm> alarms, AlarmSet set) {
    if (set.places.isEmpty) return false;
    final existing = alarms.map((a) => a.label).toSet();
    return set.places.every((place) => existing.contains(place.label));
  }

  /// Ledger value for an alarm the user changed. The file must not overwrite it.
  static const keptByUser = 'user';

  /// Fingerprint of the fields a set file writes onto an alarm.
  static String fingerprint(LocationAlarm alarm) {
    final days = alarm.repeatDays.toList()..sort();
    final window = alarm.activeWindow;
    return [
      alarm.latitude.toStringAsFixed(6),
      alarm.longitude.toStringAsFixed(6),
      alarm.radiusMeters.toStringAsFixed(1),
      alarm.everyEntry ? '1' : '0',
      alarm.autoEndOnExit ? '1' : '0',
      alarm.triggerOnEntry.toString(),
      days.join(','),
      if (window == null) '-' else '${window.startMinute}-${window.endMinute}',
    ].join('|');
  }

  /// Refreshes pin and schedule on existing exact labels. Does not create.
  ///
  /// [ledger] maps an alarm id to the fingerprint last written by a set file,
  /// or [keptByUser]. An alarm that does not still match that fingerprint is
  /// left alone. With no prior fingerprint, an alarm that already differs from
  /// the file is treated as the user's copy (an upgrade from an older build).
  static AlarmSetChange refreshSchedules(
    List<LocationAlarm> alarms,
    AlarmSet set, {
    Map<String, String>? ledger,
  }) {
    final placeByLabel = {for (final place in set.places) place.label: place};
    final updated = <LocationAlarm>[];
    final next = <LocationAlarm>[];

    for (final alarm in alarms) {
      final place = placeByLabel[alarm.label];
      if (place == null) {
        next.add(alarm);
        continue;
      }
      final template = fingerprint(_apply(alarm, place));
      final current = fingerprint(alarm);
      final previous = ledger?[alarm.id];
      final edited = previous == keptByUser || (previous != null && previous != current);
      if (edited || (previous == null && current != template)) {
        ledger?[alarm.id] = keptByUser;
        next.add(alarm);
        continue;
      }
      if (current == template) {
        ledger?[alarm.id] = template;
        next.add(alarm);
        continue;
      }
      final synced = _apply(alarm, place);
      ledger?[alarm.id] = fingerprint(synced);
      updated.add(synced);
      next.add(synced);
    }

    return AlarmSetChange(
      alarms: next,
      added: const [],
      updated: updated,
      removed: const [],
    );
  }

  /// Adds missing places. Existing alarms are refreshed only when [ledger]
  /// says the file last wrote them and the user has not changed them since.
  static AlarmSetChange enable(
    List<LocationAlarm> alarms,
    AlarmSet set, {
    DateTime? now,
    String Function()? newId,
    Map<String, String>? ledger,
  }) {
    final refreshed = refreshSchedules(alarms, set, ledger: ledger);
    final existingLabels = refreshed.alarms.map((a) => a.label).toSet();
    final createdAt = now ?? DateTime.now();
    final idFactory = newId ?? () => DateTime.now().microsecondsSinceEpoch.toString();

    final added = <LocationAlarm>[];
    for (final place in set.places) {
      if (existingLabels.contains(place.label)) continue;
      added.add(
        _apply(
          LocationAlarm(
            id: idFactory(),
            label: place.label,
            latitude: place.latitude,
            longitude: place.longitude,
            radiusMeters: place.radiusMeters,
            isActive: true,
            createdAt: createdAt,
          ),
          place,
        ),
      );
      existingLabels.add(place.label);
      ledger?[added.last.id] = fingerprint(added.last);
    }

    return AlarmSetChange(
      alarms: [...refreshed.alarms, ...added],
      added: added,
      updated: refreshed.updated,
      removed: const [],
    );
  }

  /// Removes alarms whose label exactly matches a place in [set].
  /// Renamed alarms are kept.
  static AlarmSetChange disable(
    List<LocationAlarm> alarms,
    AlarmSet set, {
    Map<String, String>? ledger,
  }) {
    final labels = set.places.map((place) => place.label).toSet();
    if (labels.isEmpty) {
      return AlarmSetChange(
        alarms: alarms,
        added: const [],
        updated: const [],
        removed: const [],
      );
    }

    final kept = <LocationAlarm>[];
    final removed = <LocationAlarm>[];
    for (final alarm in alarms) {
      if (labels.contains(alarm.label)) {
        removed.add(alarm);
      } else {
        kept.add(alarm);
      }
    }
    if (ledger != null) {
      for (final alarm in removed) {
        ledger.remove(alarm.id);
      }
    }

    return AlarmSetChange(
      alarms: kept,
      added: const [],
      updated: const [],
      removed: removed,
    );
  }

  static LocationAlarm _apply(LocationAlarm alarm, AlarmSetPlace place) {
    return alarm.copyWith(
      latitude: place.latitude,
      longitude: place.longitude,
      radiusMeters: place.radiusMeters,
      repeatDays: place.repeatDays,
      everyEntry: place.everyEntry,
      autoEndOnExit: place.autoEndOnExit,
      activeWindow: place.activeWindow,
      clearActiveWindow: place.activeWindow == null,
      triggerOnEntry: 1,
    );
  }

  static bool _differs(LocationAlarm a, LocationAlarm b) =>
      a.latitude != b.latitude ||
      a.longitude != b.longitude ||
      a.radiusMeters != b.radiusMeters ||
      a.everyEntry != b.everyEntry ||
      a.autoEndOnExit != b.autoEndOnExit ||
      a.triggerOnEntry != b.triggerOnEntry ||
      a.activeWindow != b.activeWindow ||
      a.repeatDays.length != b.repeatDays.length ||
      !a.repeatDays.containsAll(b.repeatDays);
}
