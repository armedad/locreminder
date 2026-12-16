import 'package:http/http.dart' as http;

/// Downloads an alarm-set JSON document from an http or https address.
class AlarmSetLoader {
  AlarmSetLoader({http.Client? httpClient}) : _http = httpClient;

  final http.Client? _http;

  static const maxBytes = 2 * 1000 * 1000;

  Future<String?> fetch(Uri uri) async {
    if (uri.scheme != 'http' && uri.scheme != 'https') return null;
    if (uri.host.isEmpty) return null;
    final client = _http ?? http.Client();
    final close = _http == null;
    try {
      final response = await client
          .get(uri, headers: const {'User-Agent': 'LocReminder'})
          .timeout(const Duration(seconds: 20));
      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      if (response.bodyBytes.length > maxBytes) return null;
      return response.body;
    } catch (_) {
      return null;
    } finally {
      if (close) client.close();
    }
  }
}
