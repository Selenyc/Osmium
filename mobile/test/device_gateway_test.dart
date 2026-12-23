import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:osmium_network/device_gateway.dart';

void main() {
  const origin = 'wss://stream.example:9443';
  String bundle({String address = '192.0.2.1', String server = origin}) =>
      'OSG1:${jsonEncode({'server': server, 'address': address, 'pfx': 'AA=='})}';

  test('only an existing explicit WSS host and port can be paired', () {
    expect(DeviceGateway.supports(origin), isTrue);
    for (final invalid in [
      'https://stream.example:9443',
      'wss://stream.example',
      'wss://stream.example:9443/tag',
      'wss://stream.example:9443#other',
      'wss://stream.example:9443?x=y',
      'wss://user@stream.example:9443',
      'wss://127.0.0.1:9443',
    ]) {
      expect(DeviceGateway.supports(invalid), isFalse);
    }
    expect(DeviceGateway.matches(origin, bundle()), isTrue);
    expect(
      DeviceGateway.matches(origin, bundle(server: 'wss://other.example:9443')),
      isFalse,
    );
    expect(
      DeviceGateway.matches(
        origin,
        bundle(server: 'wss://stream.example:9943'),
      ),
      isFalse,
    );
  });

  test('QR input cannot route traffic to a local or arbitrary DNS name', () {
    for (final address in [
      'localhost',
      '127.0.0.1',
      '::1',
      '::ffff:192.0.2.1',
      '0.0.0.0',
      '10.0.0.1',
      '192.168.1.1',
      '100.64.0.1',
      '172.16.0.1',
      '169.254.0.1',
      '224.0.0.1',
      '192.0.2.1:80',
      'other.example',
      '255.255.255.255',
    ]) {
      expect(DeviceGateway.matches(origin, bundle(address: address)), isFalse);
    }
  });

  test('incomplete or corrupt pairing fails without echoing QR contents', () {
    for (final value in [
      'OSG1:null',
      'OSG1:{',
      'OSK1:invalid',
      'OSG1:${'x' * 2049}',
    ]) {
      expect(DeviceGateway.matches(origin, value), isFalse);
    }
    expect(DeviceGateway.validUnlock('OSK1:${'A' * 48}'), isTrue);
    expect(DeviceGateway.validUnlock('OSK1:${'A' * 47}'), isFalse);
    for (final pair in [bundle(), '${bundle()}\nOSK1:${'B' * 48}']) {
      expect(
        () => DeviceGateway.fromPair(origin, pair),
        throwsA(
          isA<FormatException>().having(
            (e) => e.toString(),
            'sanitized error',
            'FormatException: Invalid gateway pairing',
          ),
        ),
      );
    }
  });
}
