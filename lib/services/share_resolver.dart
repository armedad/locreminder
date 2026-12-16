import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import 'geocoding_service.dart';
import 'shared_place.dart';

/// A place ready to save: coordinates, and a name for the alarm.
class ResolvedShare {
  const ResolvedShare({
    required this.position,
    required this.label,
  });

  final LatLng position;
  final String label;
}

/// Turns a [SharedPlace] into coordinates.
///
/// Short Maps links are followed once. A named address is geocoded only when
/// the share did not already include a position.
class ShareResolver {
  ShareResolver({
    http.Client? httpClient,
    GeocodingService? geocoding,
  })  : _http = httpClient,
        _geocoding = geocoding ?? GeocodingService();

  final http.Client? _http;
  final GeocodingService _geocoding;

  Future<ResolvedShare?> resolve(SharedPlace place) async {
    var position = place.position;
    var label = place.label;
    var address = place.addressQuery;

    if (position == null && place.expandUrl != null) {
      final expanded = await _expand(place.expandUrl!);
      if (expanded != null) {
        final again = parseSharedPlace(text: expanded);
        position = again?.position;
        label ??= again?.label;
        address ??= again?.addressQuery;
      }
    }

    if (position == null && address != null && address.trim().isNotEmpty) {
      final outcome = await _geocoding.search(address);
      if (!outcome.reachedService || outcome.results.isEmpty) return null;
      final hit = outcome.results.first;
      position = LatLng(hit.latitude, hit.longitude);
      label ??= hit.shortName;
    }

    if (position == null) return null;
    final name = (label == null || label.trim().isEmpty) ? 'Shared place' : label.trim();
    return ResolvedShare(position: position, label: name);
  }

  Future<String?> _expand(Uri uri) async {
    final client = _http ?? http.Client();
    final close = _http == null;
    try {
      final response = await client
          .get(uri, headers: const {'User-Agent': 'LocReminder'})
          .timeout(const Duration(seconds: 8));
      final finalUrl = response.request?.url.toString() ?? uri.toString();
      final body = response.body.length > 200000
          ? response.body.substring(0, 200000)
          : response.body;
      return '$finalUrl\n$body';
    } catch (_) {
      return null;
    } finally {
      if (close) client.close();
    }
  }
}
