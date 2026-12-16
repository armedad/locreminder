import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:locreminder/models/alarm_set.dart';
import 'package:locreminder/models/location_alarm.dart';
import 'package:locreminder/services/alarm_set_folder.dart';
import 'package:locreminder/services/alarm_set_loader.dart';
import 'package:locreminder/services/alarm_set_service.dart';
import 'package:locreminder/services/bundled_alarm_sets.dart';

AlarmSet _parse(String source, {String id = 'sample'}) {
  final set = AlarmSet.parseJson(source, id: id);
  expect(set, isNotNull);
  return set!;
}

const _bellevue = '''
{
  "title": "Bellevue speed cameras",
  "radiusMeters": 300,
  "everyEntry": true,
  "repeatDays": [1, 2, 3, 4, 5, 6, 7],
  "autoEndOnExit": true,
  "places": [
    {"label": "Bellevue speed: 148th Ave NE", "latitude": 47.6205, "longitude": -122.1429},
    {"label": "Bellevue school: Stevenson", "latitude": 47.61702, "longitude": -122.14907, "schoolZone": true}
  ]
}
''';

LocationAlarm _manual(String label) => LocationAlarm(
      id: 'manual-$label',
      label: label,
      latitude: 1,
      longitude: 2,
      radiusMeters: 100,
      isActive: true,
      createdAt: DateTime.utc(2026, 1, 1),
    );

void main() {
  group('AlarmSet.parse', () {
    test('schoolZone uses weekdays 7-17 and a corridor stays 24/7', () {
      final set = _parse(_bellevue);
      final corridor = set.places.first;
      final school = set.places.last;
      expect(corridor.repeatDays, RepeatSchedule.daily);
      expect(corridor.activeWindow, isNull);
      expect(corridor.radiusMeters, 300);
      expect(school.repeatDays, RepeatSchedule.weekdays);
      expect(school.activeWindow, AlarmSet.schoolWindow);
      expect(school.everyEntry, isTrue);
      expect(school.autoEndOnExit, isTrue);
    });

    test('rejects a file with no places or a duplicate label', () {
      expect(AlarmSet.parseJson('{"title":"X","places":[]}', id: 'x'), isNull);
      expect(
        AlarmSet.parseJson(
          '{"places":[{"label":"A","latitude":1,"longitude":2},{"label":"A","latitude":3,"longitude":4}]}',
          id: 'dup',
        ),
        isNull,
      );
    });
  });

  group('AlarmSetService', () {
    test('isEnabled is false until every place exists', () {
      final set = _parse(_bellevue);
      expect(AlarmSetService.isEnabled(const [], set), isFalse);
      final partial = [
        LocationAlarm(
          id: '1',
          label: set.places.first.label,
          latitude: 0,
          longitude: 0,
          radiusMeters: 300,
          isActive: true,
          createdAt: DateTime.utc(2026, 1, 1),
          everyEntry: true,
        ),
      ];
      expect(AlarmSetService.isEnabled(partial, set), isFalse);
    });

    test('enable applies each place schedule', () {
      final set = _parse(_bellevue);
      var n = 0;
      final change = AlarmSetService.enable(
        [_manual('Keep me')],
        set,
        now: DateTime.utc(2026, 6, 1),
        newId: () => 'id-${n++}',
      );
      expect(change.added, hasLength(2));
      final school = change.added.last;
      expect(school.repeatDays, RepeatSchedule.weekdays);
      expect(school.activeWindow, AlarmSet.schoolWindow);
      expect(change.added.first.repeatDays, RepeatSchedule.daily);
      expect(change.added.first.activeWindow, isNull);
      expect(AlarmSetService.isEnabled(change.alarms, set), isTrue);
    });

    test('refreshSchedules keeps an alarm the user already changed', () {
      final set = _parse(_bellevue);
      final school = set.places.last;
      final edited = LocationAlarm(
        id: '1',
        label: school.label,
        latitude: 1,
        longitude: 2,
        radiusMeters: 300,
        isActive: true,
        createdAt: DateTime.utc(2026, 1, 1),
        repeatDays: RepeatSchedule.daily,
        everyEntry: true,
      );
      final ledger = <String, String>{};
      final change = AlarmSetService.refreshSchedules([edited], set, ledger: ledger);
      expect(change.updated, isEmpty);
      expect(change.alarms.single.latitude, 1);
      expect(ledger[edited.id], AlarmSetService.keptByUser);
    });

    test('refreshSchedules updates an alarm that still matches the last file', () {
      final set = _parse(_bellevue);
      final school = set.places.last;
      final stock = LocationAlarm(
        id: '1',
        label: school.label,
        latitude: school.latitude,
        longitude: school.longitude,
        radiusMeters: school.radiusMeters,
        isActive: true,
        createdAt: DateTime.utc(2026, 1, 1),
        repeatDays: RepeatSchedule.daily,
        everyEntry: true,
        autoEndOnExit: true,
      );
      final ledger = {stock.id: AlarmSetService.fingerprint(stock)};
      final change = AlarmSetService.refreshSchedules([stock], set, ledger: ledger);
      expect(change.updated, hasLength(1));
      expect(change.updated.single.latitude, school.latitude);
      expect(change.updated.single.repeatDays, RepeatSchedule.weekdays);
      expect(change.updated.single.activeWindow, AlarmSet.schoolWindow);
      expect(ledger[stock.id], AlarmSetService.fingerprint(change.updated.single));
    });

    test('refreshSchedules stamps an untouched alarm and does not rewrite it', () {
      final set = _parse(_bellevue);
      final place = set.places.first;
      final stock = LocationAlarm(
        id: 'stock',
        label: place.label,
        latitude: place.latitude,
        longitude: place.longitude,
        radiusMeters: place.radiusMeters,
        isActive: true,
        createdAt: DateTime.utc(2026, 1, 1),
        repeatDays: place.repeatDays,
        everyEntry: place.everyEntry,
        autoEndOnExit: place.autoEndOnExit,
        activeWindow: place.activeWindow,
      );
      final ledger = <String, String>{};
      final change = AlarmSetService.refreshSchedules([stock], set, ledger: ledger);
      expect(change.updated, isEmpty);
      expect(ledger[stock.id], AlarmSetService.fingerprint(stock));
    });

    test('enable is idempotent for labels already present', () {
      final set = _parse(_bellevue);
      final first = AlarmSetService.enable(const [], set, newId: () => 'a');
      var n = 0;
      final second = AlarmSetService.enable(
        first.alarms,
        set,
        newId: () => 'b-${n++}',
      );
      expect(second.added, isEmpty);
      expect(second.alarms, hasLength(2));
    });

    test('disable removes only exact labels', () {
      final set = _parse(_bellevue);
      final enabled = AlarmSetService.enable(
        [_manual('Keep me')],
        set,
        newId: () => 'n',
      );
      final renamed = enabled.alarms.map((alarm) {
        if (alarm.label == set.places.first.label) {
          return alarm.copyWith(label: '${alarm.label} renamed');
        }
        return alarm;
      }).toList();
      final change = AlarmSetService.disable(renamed, set);
      expect(change.removed, hasLength(1));
      expect(
        change.alarms.map((a) => a.label),
        containsAll(['Keep me', '${set.places.first.label} renamed']),
      );
      expect(AlarmSetService.isEnabled(change.alarms, set), isFalse);
    });
  });

  group('AlarmSetFolder', () {
    test('loads json files and skips a bad one', () async {
      final dir = await Directory.systemTemp.createTemp('alarm-sets');
      addTearDown(() => dir.delete(recursive: true));
      await File('${dir.path}/beta.json').writeAsString(_bellevue);
      await File('${dir.path}/notes.txt').writeAsString('ignore');
      await File('${dir.path}/broken.json').writeAsString('{');
      final sets = await AlarmSetFolder(dir).load();
      expect(sets, hasLength(1));
      expect(sets.single.id, 'beta');
      expect(sets.single.title, 'Bellevue speed cameras');
    });

    test('install writes a valid set and refuses a bad one', () async {
      final dir = await Directory.systemTemp.createTemp('alarm-sets');
      addTearDown(() => dir.delete(recursive: true));
      final folder = AlarmSetFolder(dir);
      final saved = await folder.install('My Places.json', _bellevue);
      expect(saved?.title, 'Bellevue speed cameras');
      expect(File('${dir.path}/My_Places.json').existsSync(), isTrue);
      expect(await folder.install('nope.json', '{}'), isNull);
      expect(File('${dir.path}/nope.json').existsSync(), isFalse);
    });

    test('filenameForUrl uses the last path segment', () {
      expect(
        AlarmSetFolder.filenameForUrl(Uri.parse('https://example.com/sets/bellevue.json')),
        'bellevue.json',
      );
      expect(
        AlarmSetFolder.filenameForUrl(Uri.parse('https://example.com/sets/bellevue')),
        'bellevue.json',
      );
      expect(
        AlarmSetFolder.filenameForUrl(Uri.parse('https://example.com/')),
        'alarm-set.json',
      );
    });
  });

  group('BundledAlarmSets', () {
    test('writes shipped files and skips unchanged bytes', () async {
      final dir = await Directory.systemTemp.createTemp('bundled-sets');
      addTearDown(() => dir.delete(recursive: true));
      await BundledAlarmSets.writeIfChanged(dir, {
        'bellevue-speed-cameras.json': [1, 2, 3],
      });
      final file = File('${dir.path}/bellevue-speed-cameras.json');
      final firstWrite = file.lastModifiedSync();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await BundledAlarmSets.writeIfChanged(dir, {
        'bellevue-speed-cameras.json': [1, 2, 3],
      });
      expect(file.lastModifiedSync(), firstWrite);
      await BundledAlarmSets.writeIfChanged(dir, {
        'bellevue-speed-cameras.json': [4, 5],
      });
      expect(await file.readAsBytes(), [4, 5]);
    });
  });

  group('AlarmSetLoader', () {
    test('fetch returns a successful body and rejects other schemes', () async {
      final loader = AlarmSetLoader(
        httpClient: MockClient((request) async {
          return http.Response(_bellevue, 200);
        }),
      );
      expect(
        await loader.fetch(Uri.parse('https://example.com/places.json')),
        _bellevue,
      );
      expect(await loader.fetch(Uri.parse('file:///tmp/places.json')), isNull);
    });
  });

  group('private camera catalogs', () {
    test('Bellevue and Seattle JSON still match the old catalogs', () {
      final bellevueFile = File('alarm-sets/bellevue-speed-cameras.json');
      final seattleFile = File('alarm-sets/seattle-speed-cameras.json');
      // These files stay off the upstream branch. The check runs only where they exist.
      if (!bellevueFile.existsSync() || !seattleFile.existsSync()) return;
      final bellevue = AlarmSet.parseJson(
        bellevueFile.readAsStringSync(),
        id: 'bellevue-speed-cameras',
      )!;
      final seattle = AlarmSet.parseJson(
        seattleFile.readAsStringSync(),
        id: 'seattle-speed-cameras',
      )!;
      expect(bellevue.places, hasLength(10));
      expect(
        bellevue.places.where((p) => p.activeWindow != null),
        hasLength(3),
      );
      expect(seattle.places.length, greaterThan(70));
      expect(
        seattle.places.where((p) => p.label.startsWith('Seattle speed:')),
        hasLength(4),
      );
      expect(
        seattle.places.where((p) => p.repeatDays.length == 5),
        hasLength(70),
      );
    });
  });
}
