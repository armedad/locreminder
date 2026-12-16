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

  /// Refreshes pin and schedule on existing exact labels. Does not create.
  static AlarmSetChange refreshSchedules(List<LocationAlarm> alarms, AlarmSet set) {
    final placeByLabel = {for (final place in set.places) place.label: place};
    final updated = <LocationAlarm>[];
    final next = <LocationAlarm>[];

    for (final alarm in alarms) {
      final place = placeByLabel[alarm.label];
      if (place == null) {
        next.add(alarm);
        continue;
      }
      final synced = _apply(alarm, place);
      if (_differs(alarm, synced)) {
        updated.add(synced);
        next.add(synced);
      } else {
        next.add(alarm);
      }
    }

    return AlarmSetChange(
      alarms: next,
      added: const [],
      updated: updated,
      removed: const [],
    );
  }

  /// Adds missing places and refreshes ones already saved under the same label.
  static AlarmSetChange enable(
    List<LocationAlarm> alarms,
    AlarmSet set, {
    DateTime? now,
    String Function()? newId,
  }) {
    final refreshed = refreshSchedules(alarms, set);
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
  static AlarmSetChange disable(List<LocationAlarm> alarms, AlarmSet set) {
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
