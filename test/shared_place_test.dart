import 'package:flutter_test/flutter_test.dart';
import 'package:locreminder/services/shared_place.dart';

void main() {
  group('parseSharedPlace', () {
    test('reads a geo URI', () {
      final place = parseSharedPlace(data: 'geo:47.61015,-122.20150');
      expect(place?.position?.latitude, closeTo(47.61015, 1e-5));
      expect(place?.position?.longitude, closeTo(-122.20150, 1e-5));
    });

    test('reads geo query coordinates and keeps a zero path from winning', () {
      final place = parseSharedPlace(
        data: 'geo:0,0?q=47.61015,-122.20150(Pike Place)',
      );
      expect(place?.position?.latitude, closeTo(47.61015, 1e-5));
      expect(place?.position?.longitude, closeTo(-122.20150, 1e-5));
    });

    test('reads a Google Maps place link', () {
      final place = parseSharedPlace(
        text: 'Pike Place Market\n'
            'https://www.google.com/maps/place/Pike+Place+Market/@47.609722,-122.3425,17z',
      );
      expect(place?.position?.latitude, closeTo(47.609722, 1e-5));
      expect(place?.position?.longitude, closeTo(-122.3425, 1e-5));
      expect(place?.label, 'Pike Place Market');
    });

    test('reads q=lat,lng and a !3d!4d pin', () {
      final query = parseSharedPlace(
        text: 'https://maps.google.com/?q=47.6101,-122.2015',
      );
      expect(query?.position?.latitude, closeTo(47.6101, 1e-4));
      expect(query?.position?.longitude, closeTo(-122.2015, 1e-4));

      final bang = parseSharedPlace(
        text: 'https://www.google.com/maps/place/X/data=!3d47.45!4d-122.30',
      );
      expect(bang?.position?.latitude, closeTo(47.45, 1e-4));
      expect(bang?.position?.longitude, closeTo(-122.30, 1e-4));
    });

    test('keeps a Maps short link to expand when it has no coordinates', () {
      final place = parseSharedPlace(
        subject: 'Airport',
        text: 'https://maps.app.goo.gl/abc123',
      );
      expect(place?.position, isNull);
      expect(place?.expandUrl?.host, 'maps.app.goo.gl');
      expect(place?.label, 'Airport');
    });

    test('geocodes a calendar Where line and does not geocode a title alone', () {
      final located = parseSharedPlace(
        subject: 'Dinner',
        text: 'When: Thu 6:00 PM\nWhere: 400 Broad St, Seattle',
      );
      expect(located?.position, isNull);
      expect(located?.label, 'Dinner');
      expect(located?.addressQuery, '400 Broad St, Seattle');

      expect(
        parseSharedPlace(subject: 'Dinner', text: 'When: Thu 6:00 PM'),
        isNull,
      );
    });

    test('uses a maps search query as the address when it is not coordinates', () {
      final place = parseSharedPlace(
        text: 'https://www.google.com/maps/search/?api=1&query=Pike+Place+Market',
      );
      expect(place?.position, isNull);
      expect(place?.addressQuery, 'Pike Place Market');
    });
  });
}
