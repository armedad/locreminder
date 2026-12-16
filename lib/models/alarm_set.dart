import 'dart:convert';

import 'location_alarm.dart';

/// One place inside an [AlarmSet], with the schedule already resolved.
class AlarmSetPlace {
  const AlarmSetPlace({
    required this.label,
    required this.latitude,
    required this.longitude,
    required this.radiusMeters,
    required this.everyEntry,
    required this.repeatDays,
    required this.autoEndOnExit,
    this.activeWindow,
  });

  final String label;
  final double latitude;
  final double longitude;
  final double radiusMeters;
  final bool everyEntry;
  final Set<int> repeatDays;
  final bool autoEndOnExit;
  final ActiveTimeWindow? activeWindow;
}

/// A named group of alarms loaded from a JSON file.
///
/// The file is not part of the app build. Drop it in the alarm-sets folder
/// (or import it) and the drawer offers a switch for the whole group.
///
/// ```json
/// {
///   "title": "Bellevue speed cameras",
///   "radiusMeters": 300,
///   "everyEntry": true,
///   "repeatDays": [1, 2, 3, 4, 5, 6, 7],
///   "autoEndOnExit": true,
///   "places": [
///     {"label": "Corridor", "latitude": 47.6, "longitude": -122.1},
///     {"label": "School", "latitude": 47.6, "longitude": -122.2, "schoolZone": true}
///   ]
/// }
/// ```
///
/// `schoolZone: true` is shorthand for weekdays 07:00–17:00, every entry, and
/// stop when you leave. A place field overrides the set and that shorthand.
class AlarmSet {
  const AlarmSet({
    required this.id,
    required this.title,
    required this.places,
  });

  /// Filename without `.json`. Stable id for this file.
  final String id;
  final String title;
  final List<AlarmSetPlace> places;

  /// Weekdays 07:00–17:00, used by `schoolZone: true`.
  static final ActiveTimeWindow schoolWindow = ActiveTimeWindow(
    startMinute: 7 * 60,
    endMinute: 17 * 60,
  );

  static AlarmSet? parse(Object? decoded, {required String id}) {
    if (decoded is! Map) return null;
    final json = Map<String, dynamic>.from(decoded);
    final rawPlaces = json['places'];
    if (rawPlaces is! List || rawPlaces.isEmpty) return null;

    final setRadius = _meters(json['radiusMeters']) ?? 500;
    final setEveryEntry = json['everyEntry'] == true;
    final setDays = _days(json['repeatDays']) ?? RepeatSchedule.once;
    final setAutoEnd = json['autoEndOnExit'] == true;
    final setWindow = ActiveTimeWindow.tryParse(
      json['activeStartMinute'],
      json['activeEndMinute'],
    );

    final places = <AlarmSetPlace>[];
    final labels = <String>{};
    for (final raw in rawPlaces) {
      if (raw is! Map) return null;
      final place = Map<String, dynamic>.from(raw);
      final label = (place['label'] as String?)?.trim() ?? '';
      final latitude = _coord(place['latitude'], 90);
      final longitude = _coord(place['longitude'], 180);
      if (label.isEmpty || latitude == null || longitude == null) return null;
      if (!labels.add(label)) return null;

      final school = place['schoolZone'] == true;
      final radius = _meters(place['radiusMeters']) ?? setRadius;
      final everyEntry = place.containsKey('everyEntry')
          ? place['everyEntry'] == true
          : (setEveryEntry || school);
      final days = place.containsKey('repeatDays')
          ? (_days(place['repeatDays']) ?? RepeatSchedule.once)
          : (school ? RepeatSchedule.weekdays : setDays);
      final autoEnd = place.containsKey('autoEndOnExit')
          ? place['autoEndOnExit'] == true
          : (setAutoEnd || school);
      final window = place.containsKey('activeStartMinute') ||
              place.containsKey('activeEndMinute')
          ? ActiveTimeWindow.tryParse(
              place['activeStartMinute'],
              place['activeEndMinute'],
            )
          : (school ? schoolWindow : setWindow);

      places.add(
        AlarmSetPlace(
          label: label,
          latitude: latitude,
          longitude: longitude,
          radiusMeters: radius,
          everyEntry: everyEntry,
          repeatDays: days,
          autoEndOnExit: autoEnd,
          activeWindow: window,
        ),
      );
    }

    final title = (json['title'] as String?)?.trim();
    return AlarmSet(
      id: id,
      title: (title == null || title.isEmpty) ? id : title,
      places: places,
    );
  }

  static AlarmSet? parseJson(String source, {required String id}) {
    try {
      return parse(jsonDecode(source), id: id);
    } catch (_) {
      return null;
    }
  }

  static double? _meters(Object? raw) {
    if (raw is! num) return null;
    final value = raw.toDouble();
    if (value < 50 || value > 50000) return null;
    return value;
  }

  static double? _coord(Object? raw, double limit) {
    if (raw is! num) return null;
    final value = raw.toDouble();
    if (value.abs() > limit) return null;
    return value;
  }

  static Set<int>? _days(Object? raw) {
    if (raw == null) return null;
    if (raw is! List) return RepeatSchedule.once;
    return RepeatSchedule.sanitize(raw.map((d) => (d as num).toInt()));
  }
}
