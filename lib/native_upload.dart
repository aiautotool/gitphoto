import 'dart:io';
import 'package:flutter/services.dart';
import 'sync.dart' show prefs;

Future<int?> sendEncrypted(Uri uri, String token, Uint8List data) async {
  if (!Platform.isIOS || data.length < 256 * 1024) return null;
  final wifi = await prefs.getBool('bgWifi') ?? true;
  if (wifi) {
    final state = await const MethodChannel(
      'kcv/conditions',
    ).invokeMapMethod<String, bool>('check');
    if (state?['wifi'] != true) return null;
  }
  return const MethodChannel('kcv/upload').invokeMethod<int>('put', {
    'url': uri.toString(),
    'token': token,
    'data': data,
    'wifi': wifi,
  });
}
