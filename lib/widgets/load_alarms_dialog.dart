import 'package:flutter/material.dart';

/// What the user asked Load Alarms to do.
class LoadAlarmsChoice {
  const LoadAlarmsChoice.file() : url = null;

  const LoadAlarmsChoice.url(this.url);

  /// Web address to download. Null means open the file picker.
  final String? url;

  bool get fromFile => url == null;
}

/// Asks for a URL or a local JSON file. Returns null if dismissed.
Future<LoadAlarmsChoice?> showLoadAlarmsDialog(BuildContext context) {
  return showDialog<LoadAlarmsChoice>(
    context: context,
    builder: (context) => const _LoadAlarmsDialog(),
  );
}

class _LoadAlarmsDialog extends StatefulWidget {
  const _LoadAlarmsDialog();

  @override
  State<_LoadAlarmsDialog> createState() => _LoadAlarmsDialogState();
}

class _LoadAlarmsDialogState extends State<_LoadAlarmsDialog> {
  final _url = TextEditingController();

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  void _loadUrl() {
    final text = _url.text.trim();
    if (text.isEmpty) return;
    Navigator.of(context).pop(LoadAlarmsChoice.url(text));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Load Alarms'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Paste a web address, or choose a JSON file on this phone.'),
          const SizedBox(height: 16),
          TextField(
            controller: _url,
            autofocus: true,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.go,
            decoration: const InputDecoration(
              labelText: 'Web address',
              hintText: 'https://example.com/places.json',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => _loadUrl(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(const LoadAlarmsChoice.file()),
          child: const Text('Choose file'),
        ),
        FilledButton(
          onPressed: _loadUrl,
          child: const Text('Load'),
        ),
      ],
    );
  }
}
