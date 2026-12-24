import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:zaptv/app/home/data/models/channel.dart';
import 'package:zaptv/app/home/data/source/jiotvgo_remote_datasource.dart';

void main() {
  group('Channel JSON serialization', () {
    test('round-trips all fields including optional license info', () {
      const original = Channel(
        id: '144',
        name: 'Asianet',
        image: 'https://example.com/logo.png',
        group: 'Malayalam',
        streamUrl: 'http://127.0.0.1:5050/live/144.m3u8',
        licenseType: 'com.widevine.alpha',
        licenseKey: 'https://example.com/license',
      );

      final decoded = Channel.fromJson(original.toJson());
      expect(decoded.id, original.id);
      expect(decoded.name, original.name);
      expect(decoded.image, original.image);
      expect(decoded.group, original.group);
      expect(decoded.streamUrl, original.streamUrl);
      expect(decoded.licenseType, original.licenseType);
      expect(decoded.licenseKey, original.licenseKey);
    });
  });

  group('JiotvGoRemoteDataSource', () {
    test('fails fast on HTTP 401 without retrying or falling back', () async {
      int calls = 0;
      final client = MockClient((req) async {
        calls++;
        return http.Response('Unauthorized', 401);
      });

      final ds = JiotvGoRemoteDataSource(client: client);
      final channels = await ds.getAllChannels();

      expect(channels, isEmpty);
      expect(calls, 1);
    });

    test('fails fast when /channels returns a JSON error object', () async {
      int m3uCalls = 0;
      int jsonCalls = 0;
      final client = MockClient((req) async {
        if (req.url.path.endsWith('/playlist.m3u')) {
          m3uCalls++;
          return http.Response('', 200);
        }
        jsonCalls++;
        return http.Response('{"error": "not logged in"}', 200);
      });

      final ds = JiotvGoRemoteDataSource(client: client);
      final channels = await ds.getAllChannels();

      expect(channels, isEmpty);
      expect(m3uCalls, 1);
      expect(jsonCalls, 1);
    });

    test('retries transient SocketException and parses M3U with KODIPROP', () async {
      int calls = 0;
      final client = MockClient((req) async {
        calls++;
        if (req.url.path.endsWith('/playlist.m3u') && calls == 1) {
          throw const SocketException('Connection refused');
        }
        if (req.url.path.endsWith('/channels') && calls == 2) {
          throw const SocketException('Connection refused');
        }
        return http.Response(
          '''
#EXTM3U
#EXTINF:-1 tvg-id="144" tvg-logo="https://example.com/144.png" group-title="Malayalam",Asianet
#KODIPROP:inputstream.adaptive.license_type=clearkey
#KODIPROP:inputstream.adaptive.license_key=abc:def
http://127.0.0.1:5050/live/144.m3u8
''',
          200,
        );
      });

      final ds = JiotvGoRemoteDataSource(client: client);
      final channels = await ds.getAllChannels();

      expect(channels, hasLength(1));
      expect(channels.first.id, '144');
      expect(channels.first.name, 'Asianet');
      expect(channels.first.licenseType, 'clearkey');
      expect(channels.first.licenseKey, 'abc:def');
      expect(calls, 3);
    });
  });
}
