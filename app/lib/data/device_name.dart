import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';

String? currentDeviceName;

Future<void> loadDeviceName() async {
  try {
    currentDeviceName = await _read();
  } catch (_) {
    currentDeviceName = null;
  }
}

Future<String?> _read() async {
  final info = DeviceInfoPlugin();
  if (kIsWeb) {
    final w = await info.webBrowserInfo;
    return describeDevice(null, w.browserName.name, w.platform);
  }
  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
      final a = await info.androidInfo;
      return describeDevice(
        a.manufacturer,
        a.model,
        'Android ${a.version.release}',
      );
    case TargetPlatform.iOS:
      final i = await info.iosInfo;
      return describeDevice(
        'Apple',
        i.modelName,
        '${i.systemName} ${i.systemVersion}',
      );
    default:
      return describeDevice(null, defaultTargetPlatform.name, null);
  }
}

@visibleForTesting
String? describeDevice(String? maker, String? model, String? system) {
  String clean(String? s) =>
      (s ?? '').replaceAll(RegExp(r'[^\x20-\x7E]'), '').trim();
  var m = clean(maker);
  final mo = clean(model);
  final sys = clean(system);
  if (m.isNotEmpty && mo.toLowerCase().startsWith(m.toLowerCase())) m = '';
  if (m.isNotEmpty) m = m[0].toUpperCase() + m.substring(1);
  final name = [m, mo].where((p) => p.isNotEmpty).join(' ');
  final out = [name, sys].where((p) => p.isNotEmpty).join(', ');
  if (out.isEmpty) return null;
  return out.length > 80 ? out.substring(0, 80) : out;
}
