import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:osmium_mobile/core/constants/osmium_constants.dart';
import 'package:osmium_mobile/services/session/community_relay_connection.dart';
import 'package:osmium_mobile/services/signaling/signaling_client.dart';
import 'package:osmium_network/socket_timeout.dart' show signalingEndpoint;

void main() {
  test(
    'an explicit WSS override survives saving, reloading and reconnecting',
    () {
      const address = 'wss://relay.example:49380';
      final stored = SignalingClient.normalizeServerOverride(
        '  WSS://relay.example:49380/  ',
      );
      expect(stored, address);
      expect(SignalingClient.normalizeServerOverride(stored), address);
      expect(SignalingClient.normalizeServerUrl(stored), address);
      expect(SignalingClient.isValidServerOverride(stored), isTrue);
      expect(
        SignalingClient.apiBaseUrlFromSignaling(stored),
        'https://relay.example:49380',
      );
    },
  );

  test('default, plain host and explicit HTTPS still select HTTPS', () {
    expect(SignalingClient.normalizeServerOverride('  '), isEmpty);
    expect(
      SignalingClient.normalizeServerOverride(
        OsmiumConstants.defaultSignalingUrl,
      ),
      isEmpty,
    );
    expect(
      SignalingClient.normalizeServerUrl(null),
      OsmiumConstants.defaultSignalingUrl,
    );
    for (final raw in ['relay.example:8443', 'https://relay.example:8443/']) {
      expect(
        SignalingClient.normalizeServerOverride(raw),
        'https://relay.example:8443',
      );
    }
  });

  test(
    'WSS preserves the port, IPv6 literal and explicit path for the API',
    () {
      const address = 'wss://[::1]:9443/private';
      expect(SignalingClient.normalizeServerUrl('$address/'), address);
      expect(
        SignalingClient.apiBaseUrlFromSignaling(address),
        'https://[::1]:9443/private',
      );
    },
  );

  test(
    'custom servers cannot carry credentials, query strings or fragments',
    () {
      for (final scheme in ['https', 'wss']) {
        for (final value in [
          'user:pass@relay.example',
          'relay.example?a=1',
          'relay.example#x',
        ]) {
          expect(
            SignalingClient.isValidServerOverride('$scheme://$value'),
            isFalse,
          );
        }
      }
      expect(
        SignalingClient.isValidServerOverride('ftp://relay.example'),
        isFalse,
      );
    },
  );

  test('WSS connects at the configured path and HTTPS uses the v2 path', () {
    for (final path in ['', '/app']) {
      final host = 'relay.example:49380$path';
      expect(signalingEndpoint('wss://$host/').toString(), 'wss://$host');
      expect(
        signalingEndpoint('https://$host/').toString(),
        'https://$host/api/v2/signal',
      );
    }
    for (final raw in [
      'wss://',
      'wss://user@host',
      'wss://host?key=1',
      'wss://host#fragment',
    ]) {
      expect(() => signalingEndpoint(raw), throwsA(isA<HttpException>()));
    }
  });

  test('switching servers retains only the explicitly selected protocol', () {
    final client = SignalingClient();
    client.updateServerUrl('wss://relay.example:49380');
    expect(client.usesWss, isTrue);
    client.updateServerUrl('https://relay.example:49380');
    expect(client.usesWss, isFalse);
    client.updateServerUrl('');
    expect(client.serverUrl, OsmiumConstants.defaultSignalingUrl);
  });

  Uri relay(String server, String path) => videoRelayUri(
    serverUrl: '$server://signal.example:8443',
    relayPath: path,
    sessionId: 'test-session',
    routeId: 'test-route',
  );

  test(
    'WSS relays keep their host and path without putting tickets in the URL',
    () {
      final uri = relay('wss', 'wss://relay.example:9443/relay');
      expect(uri.scheme, 'wss');
      expect(uri.authority, 'relay.example:9443');
      expect(uri.path, '/relay');
      expect(uri.queryParameters, {
        'sessionId': 'test-session',
        'role': 'client',
        'routeId': 'test-route',
        'flow': '1',
      });
      expect(relay('wss', '/relay').scheme, 'wss');
      expect(relay('https', 'https://relay.example').path, '/relay');
      expect(relay('https', '/relay').scheme, 'https');
      expect(
        () => relay('https', 'wss://relay.example'),
        throwsFormatException,
      );
      for (final bad in [
        'ws://relay.example',
        'http://relay.example',
        '//other.example',
        'wss://a@relay.example',
        'wss://relay.example/?token=value',
        'wss://relay.example/#fragment',
      ]) {
        expect(() => relay('wss', bad), throwsFormatException);
      }
    },
  );
}
