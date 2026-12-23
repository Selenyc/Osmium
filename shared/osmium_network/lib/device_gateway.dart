// Optional private WSS ingress. The configured server remains the TLS identity.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'https_channel.dart';
import 'tls_socket.dart';

/// A paired route is scoped to one existing custom WSS origin. Neither its
/// numeric destination nor a QR code can replace the original TLS peer name.
final class DeviceGateway {
  DeviceGateway._(this.server, this._address, this._context);

  final Uri server;
  final InternetAddress _address;
  final SecurityContext _context;

  static const bundlePrefix = 'OSG1:';
  static const unlockPrefix = 'OSK1:';
  static final _unlock = RegExp(r'^OSK1:[0-9A-F]{48}$');

  static bool supports(String configured) {
    final u = Uri.tryParse(configured);
    return u != null &&
        u.isScheme('wss') &&
        u.hasPort &&
        u.host.contains('.') &&
        InternetAddress.tryParse(u.host) == null &&
        RegExp(r'^[a-z0-9.-]+$').hasMatch(u.host) &&
        u.host.length <= 253 &&
        u.userInfo.isEmpty &&
        u.port > 0 &&
        u.port <= 65535 &&
        !u.hasQuery &&
        !u.hasFragment &&
        u.path.isEmpty;
  }

  static bool validUnlock(String code) =>
      code.length == 53 && _unlock.hasMatch(code);

  static Map<String, dynamic> _parse(String configured, String code) {
    if (!supports(configured) ||
        !code.startsWith(bundlePrefix) ||
        code.length > 2048 ||
        code.contains('\n')) {
      throw const FormatException('Invalid gateway code');
    }
    final data = jsonDecode(code.substring(bundlePrefix.length));
    if (data is! Map<String, dynamic> ||
        data.length != 3 ||
        data['server'] != configured ||
        data['address'] is! String ||
        data['pfx'] is! String) {
      throw const FormatException('Gateway does not match this server');
    }
    final address = InternetAddress.tryParse(data['address'] as String);
    if (address == null ||
        address.type != InternetAddressType.IPv4 ||
        address.address != data['address'] ||
        address.isLoopback ||
        address.isLinkLocal ||
        address.isMulticast ||
        address.rawAddress.first == 0 ||
        address.rawAddress.first >= 224) {
      throw const FormatException('Invalid gateway address');
    }
    final bytes = address.rawAddress;
    if (bytes[0] == 10 ||
        (bytes[0] == 172 && bytes[1] >= 16 && bytes[1] <= 31) ||
        (bytes[0] == 192 && bytes[1] == 168) ||
        (bytes[0] == 100 && bytes[1] >= 64 && bytes[1] <= 127)) {
      throw const FormatException('Expected public IPv4');
    }
    return data;
  }

  static bool matches(String configured, String code) {
    try {
      _parse(configured, code);
      return true;
    } catch (_) {
      return false;
    }
  }

  static DeviceGateway fromPair(String configured, String pair) {
    try {
      final parts = pair.split('\n');
      if (parts.length != 2 || !validUnlock(parts.last)) {
        throw const FormatException();
      }
      final data = _parse(configured, parts.first);
      final pfx = base64.decode(data['pfx'] as String);
      final password = parts.last.substring(unlockPrefix.length);
      final context = SecurityContext(withTrustedRoots: true);
      try {
        context.usePrivateKeyBytes(pfx, password: password);
        context.useCertificateChainBytes(pfx, password: password);
      } finally {
        pfx.fillRange(0, pfx.length, 0);
      }
      return DeviceGateway._(
        Uri.parse(configured),
        InternetAddress(data['address'] as String),
        context,
      );
    } catch (_) {
      // Never include a decoder exception or the QR contents in diagnostics.
      throw const FormatException('Invalid gateway pairing');
    }
  }

  bool accepts(Uri uri) =>
      uri.isScheme('https') &&
      uri.host == server.host &&
      uri.port == server.port &&
      uri.userInfo.isEmpty &&
      !uri.hasFragment;

  HttpClient newClient() {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 6)
      ..findProxy = (_) => 'DIRECT';
    client.connectionFactory = (uri, proxy, _) async {
      if (proxy != null || !accepts(uri)) {
        throw const HttpException('Gateway origin mismatch');
      }
      const limit = Duration(seconds: 5);
      RawSocket? pending;
      var cancelled = false;
      Future<Socket> connect() async {
        final tcp = pending = await RawSocket.connect(
          _address,
          443,
          timeout: limit,
        );
        if (cancelled) {
          await tcp.close();
          throw const SocketException.closed();
        }
        return secureWithTimeout(tcp, server.host, limit, context: _context);
      }

      return ConnectionTask.fromSocket(connect(), () {
        cancelled = true;
        pending?.close();
      });
    };
    return client;
  }

  Future<HttpsChannel> signal(String configured, String version) {
    if (Uri.parse(configured) != server) {
      throw const HttpException('Gateway origin mismatch');
    }
    return HttpsChannel.connect(
      configured,
      customClient: newClient(),
      signalVersion: version,
      allowHttp3: false,
    );
  }

  /// Verify mTLS before changing any account/signaling state. No token sent.
  Future<void> verify() async {
    final client = newClient();
    const limit = Duration(seconds: 7);
    try {
      final uri = server.replace(scheme: 'https', path: '/__osmium/device');
      final request = await client.getUrl(uri).timeout(limit);
      request.followRedirects = false;
      final response = await request.close().timeout(limit);
      if (response.statusCode != HttpStatus.noContent) {
        throw const HttpException('Device not authorized');
      }
      await response.drain<void>().timeout(limit);
    } finally {
      client.close(force: true);
    }
  }
}
