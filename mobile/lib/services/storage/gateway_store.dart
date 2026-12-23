import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:osmium_network/device_gateway.dart';

/// Never store gateway credentials in settings, cloud backups or the clipboard.
final class GatewayStore {
  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
      synchronizable: false,
    ),
  );

  static String _key(String server) =>
      'gateway.v1.${sha256.convert(utf8.encode(server))}';

  static Future<({String pair, bool enabled})?> read(String server) async {
    final value = await _storage.read(key: _key(server));
    if (value == null ||
        value.length < 2 ||
        !DeviceGateway.matches(server, value.substring(1).split('\n').first)) {
      return null;
    }
    return (pair: value.substring(1), enabled: value[0] == '1');
  }

  static Future<void> save(String server, String? pair, bool enabled) async {
    final key = _key(server);
    if (pair == null) {
      await _storage.delete(key: key);
      if (await _storage.containsKey(key: key)) {
        throw StateError('Delete failed');
      }
      return;
    }
    final value = (enabled ? '1' : '0') + pair;
    await _storage.write(key: key, value: value);
    if (await _storage.read(key: key) != value) throw StateError('Save failed');
  }
}
