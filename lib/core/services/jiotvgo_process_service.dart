import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:zaptv/core/config/locator.dart';
import 'package:zaptv/core/ffi/jiotv_go_ffi.dart';
import 'package:zaptv/core/services/hive_db.dart';
import 'package:zaptv/core/services/talker_service.dart';

/// Pure FFI manager for the JioTV-Go server.
class JiotvGoProcessService {
  static const String _host = '127.0.0.1';
  static const int _port = 5050;
  static const String baseUrl = 'http://$_host:$_port';

  final JiotvGoFfi _ffi = JiotvGoFfi();
  Future<void>? _startFuture;

  /// Whether the server is running via FFI.
  bool get isRunning => _ffi.isRunning;

  /// Initialize and start the JioTV-Go server via FFI.
  /// Concurrent calls await the same in-flight startup future.
  Future<void> initAndStart() {
    return _startFuture ??= _doInitAndStart().whenComplete(() {
      _startFuture = null;
    });
  }

  Future<void> _doInitAndStart() async {
    try {
      if (_ffi.isRunning && await isServerRunning()) {
        talker.info('[JioTV FFI] Server is already running on $baseUrl');
        return;
      }

      if (!_ffi.isLoaded && await isServerRunning()) {
        talker.info('[JioTV FFI] External server is already running on $baseUrl');
        return;
      }

      talker.info('[JioTV FFI] Loading shared library libjiotv_go...');
      if (!_ffi.load()) {
        talker.warning('[JioTV FFI] Failed to load libjiotv_go shared library');
        return;
      }

      final dataDir = await _getDataDir();
      talker.info('[JioTV FFI] Starting JioTV-Go server with dataDir=$dataDir');
      final result = _ffi.startServer(port: '$_port', dataDir: dataDir);
      if (result == 0) {
        talker.info(
          '[JioTV FFI] Server started successfully, waiting for it to become ready...',
        );
        await _waitForServerReady();
      } else {
        final err = _ffi.getLastError();
        talker.error('[JioTV FFI] Server start error: $err');
      }
    } catch (e, st) {
      talker.handle(e, st, '[JioTV FFI] Initialization failed');
    }
  }

  /// Ensure the server is running. If not, start it and wait for it to be ready.
  Future<void> ensureRunning() async {
    if (_startFuture != null) {
      await _startFuture;
      if (await isServerRunning()) return;
    }
    if (_ffi.isRunning && await isServerRunning()) return;
    await initAndStart();
  }

  /// Poll with fast initial checks and gradual backoff up to ~10 seconds.
  Future<void> _waitForServerReady() async {
    final stopwatch = Stopwatch()..start();
    const maxWait = Duration(seconds: 10);
    int delayMs = 50;

    while (stopwatch.elapsed < maxWait) {
      if (await isServerRunning()) {
        talker.info(
          '[JioTV FFI] Server is ready after ${stopwatch.elapsedMilliseconds}ms',
        );
        return;
      }
      await Future.delayed(Duration(milliseconds: delayMs));
      if (delayMs < 250) {
        delayMs = (delayMs * 2).clamp(50, 250);
      }
    }
    talker.warning('[JioTV FFI] Server did not become ready within 10s');
  }

  /// Returns true if the JioTV-Go server port is accepting TCP connections.
  Future<bool> isServerRunning() async {
    try {
      final socket = await Socket.connect(
        _host,
        _port,
        timeout: const Duration(milliseconds: 300),
      );
      socket.destroy();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Returns true if the server has a valid authenticated session.
  /// Ensures the server is running before checking.
  Future<bool> isLoggedIn() async {
    try {
      await ensureRunning();

      if (_ffi.hasIsLoggedIn) {
        return _ffi.isLoggedIn();
      }

      final response = await http
          .get(Uri.parse(baseUrl))
          .timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        return response.body.contains('Logout from account') &&
            !response.body.contains('Open login dialog');
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  String _formatMobile(String mobile) {
    var cleaned = mobile.replaceAll(RegExp(r'[^0-9+]'), '');
    if (!cleaned.startsWith('+')) {
      if (cleaned.length == 10) {
        cleaned = '+91$cleaned';
      } else if (cleaned.length == 12 && cleaned.startsWith('91')) {
        cleaned = '+$cleaned';
      }
    }
    return cleaned;
  }

  String _extractErrorMessage(String body, String fallback) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map && decoded['message'] != null) {
        final msg = decoded['message'].toString().trim();
        // Unwrap nested upstream Jio JSON error if embedded in Go's error string:
        // e.g. 'request failed with status code: 400 body: {"code":1002,"message":"..."}'
        final bodyMarkerIdx = msg.indexOf('body:');
        if (bodyMarkerIdx != -1) {
          final innerRaw = msg.substring(bodyMarkerIdx + 'body:'.length).trim();
          try {
            final innerDecoded = jsonDecode(innerRaw);
            if (innerDecoded is Map && innerDecoded['message'] != null) {
              final innerMsg = innerDecoded['message'].toString().trim();
              if (innerMsg.isNotEmpty) return innerMsg;
            }
          } catch (_) {}
        }
        if (msg.isNotEmpty) return msg;
      }
    } catch (_) {}
    return fallback;
  }

  Future<Map<String, dynamic>> sendOtp(String mobileNumber) async {
    final formatted = _formatMobile(mobileNumber);
    talker.info('[ProcessService] Sending OTP to $formatted');

    await ensureRunning();
    if (!await isServerRunning()) {
      final ffiErr = _ffi.getLastError();
      return {
        'success': false,
        'message': ffiErr != null && ffiErr.isNotEmpty
            ? 'JioTV server unavailable: $ffiErr'
            : 'JioTV server is not running. Please try again.',
      };
    }

    final url = '$baseUrl/login/sendOTP';
    try {
      final res = await http
          .post(
            Uri.parse(url),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'number': formatted}),
          )
          .timeout(const Duration(seconds: 15));
      talker.info(
        '[ProcessService] sendOTP response code: ${res.statusCode}, body: ${res.body}',
      );
      if (res.statusCode == 200) {
        return {'success': true, 'message': 'OTP sent successfully'};
      }
      return {
        'success': false,
        'message': _extractErrorMessage(
          res.body,
          'Failed to send OTP. Please check mobile number.',
        ),
      };
    } catch (e, st) {
      talker.error('[ProcessService] sendOtp failed', e, st);
      return {
        'success': false,
        'message': 'Could not connect to JioTV server.',
      };
    }
  }

  Future<Map<String, dynamic>> verifyOtp(
    String mobileNumber,
    String otp,
  ) async {
    final formatted = _formatMobile(mobileNumber);
    talker.info(
      '[ProcessService] Verifying OTP for $formatted (OTP length: ${otp.length})',
    );

    await ensureRunning();
    if (!await isServerRunning()) {
      final ffiErr = _ffi.getLastError();
      return {
        'success': false,
        'message': ffiErr != null && ffiErr.isNotEmpty
            ? 'JioTV server unavailable: $ffiErr'
            : 'JioTV server is not running. Please try again.',
      };
    }

    final url = '$baseUrl/login/verifyOTP';
    try {
      final res = await http
          .post(
            Uri.parse(url),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'number': formatted, 'otp': otp}),
          )
          .timeout(const Duration(seconds: 15));
      talker.info(
        '[ProcessService] verifyOTP response code: ${res.statusCode}, body: ${res.body}',
      );
      if (res.statusCode == 200) {
        try {
          final decoded = jsonDecode(res.body);
          if (decoded is Map && decoded['status'] == 'success') {
            return {'success': true, 'message': 'OTP verified successfully'};
          }
          if (decoded is Map) {
            return {
              'success': false,
              'message':
                  decoded['message']?.toString() ??
                  'Failed to verify OTP. Please check the code.',
            };
          }
        } catch (_) {}
        return {'success': true, 'message': 'OTP verified successfully'};
      }
      return {
        'success': false,
        'message': _extractErrorMessage(
          res.body,
          'Failed to verify OTP. Please check the code.',
        ),
      };
    } catch (e, st) {
      talker.error('[ProcessService] verifyOtp failed', e, st);
      return {
        'success': false,
        'message': 'Could not connect to JioTV server.',
      };
    }
  }

  /// Clears stored JioTV credentials via the server's /logout handler
  /// (which updates both in-memory store/TV state and on-disk store).
  Future<void> logout() async {
    talker.info('[ProcessService] Logging out and clearing JioTV data...');
    bool httpLoggedOut = false;
    try {
      if (await isServerRunning()) {
        final client = http.Client();
        try {
          final req = http.Request('GET', Uri.parse('$baseUrl/logout'))
            ..followRedirects = false;
          final streamed = await client.send(req).timeout(
            const Duration(seconds: 10),
          );
          httpLoggedOut = streamed.statusCode < 400;
          talker.info(
            '[ProcessService] HTTP /logout status: ${streamed.statusCode}',
          );
        } finally {
          client.close();
        }
      }
    } catch (e, st) {
      talker.error('[ProcessService] HTTP logout failed', e, st);
    }

    if (!httpLoggedOut) {
      try {
        final dirPath = await _getDataDir();
        final dir = Directory(dirPath);
        if (await dir.exists()) {
          for (final entry in dir.listSync()) {
            try {
              await entry.delete(recursive: true);
            } catch (e) {
              talker.warning(
                '[ProcessService] Failed to delete ${entry.path}: $e',
              );
            }
          }
        }
      } catch (e, st) {
        talker.error('[ProcessService] Fallback logout cleanup error', e, st);
      }
    }

    try {
      await loc<HiveDb>().clearCachedJioChannels();
    } catch (e, st) {
      talker.error('[ProcessService] Failed to clear cached JioTV channels', e, st);
    }
  }

  /// Restart the server if it is not currently running.
  Future<void> restartServer() async {
    talker.info('[JioTV FFI] Restarting server...');
    stopServer();

    bool stopped = false;
    for (int i = 0; i < 20; i++) {
      await Future.delayed(const Duration(milliseconds: 250));
      if (!await isServerRunning()) {
        talker.info('[JioTV FFI] Server stopped after ${(i + 1) * 250}ms');
        stopped = true;
        break;
      }
    }

    if (!stopped) {
      talker.warning(
        '[JioTV FFI] Server did not stop within 5s, reusing running instance...',
      );
    }

    await initAndStart();
  }

  void stopServer() {
    _ffi.stopServer();
  }

  Future<String> _getDataDir() async {
    final dir = await getApplicationSupportDirectory();
    final jiotvDir = Directory('${dir.path}/jiotv_go');
    if (!await jiotvDir.exists()) {
      await jiotvDir.create(recursive: true);
    }
    return jiotvDir.path;
  }
}
