import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;

/// Service to communicate with the Go hardware inspector backend
class GoBridgeService {
  Process? _process;
  int _requestId = 0;
  final Map<int, Completer<dynamic>> _pendingRequests = {};
  StreamSubscription? _stdoutSubscription;
  StreamSubscription? _stderrSubscription;

  final _statusController = StreamController<String>.broadcast();
  Stream<String> get statusStream => _statusController.stream;

  bool get isRunning => _process != null;

  /// Start the Go backend process
  Future<void> start() async {
    if (_process != null) {
      debugPrint('Go backend already running');
      return;
    }

    final executablePath = _getExecutablePath();
    debugPrint('Starting Go backend: $executablePath');

    try {
      _process = await Process.start(
        executablePath,
        [],
        mode: ProcessStartMode.normal,
      );

      _stdoutSubscription = _process!.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(_handleResponse);

      _stderrSubscription = _process!.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) {
            debugPrint('[Go] $line');
            _statusController.add(line);
          });

      _process!.exitCode.then((code) {
        debugPrint('Go backend exited with code: $code');
        _cleanup();
      });

      // Wait a moment for the process to start
      await Future.delayed(const Duration(milliseconds: 500));

      // Test connection
      final pingResult = await call('ping', null);
      debugPrint('Go backend ready: $pingResult');
    } catch (e) {
      debugPrint('Failed to start Go backend: $e');
      _cleanup();
      rethrow;
    }
  }

  /// Stop the Go backend process
  Future<void> stop() async {
    _process?.kill();
    _cleanup();
  }

  void _cleanup() {
    _process = null;
    _stdoutSubscription?.cancel();
    _stderrSubscription?.cancel();
    for (final completer in _pendingRequests.values) {
      completer.completeError('Process terminated');
    }
    _pendingRequests.clear();
  }

  String _getExecutablePath() {
    // In development, look for the compiled Go binary
    // In production, it would be bundled with the app
    final executableDir = path.dirname(Platform.resolvedExecutable);

    // Try different possible locations
    final possiblePaths = [
      path.join(
        executableDir,
        'data',
        'flutter_assets',
        'assets',
        'inspector.exe',
      ),
      path.join(executableDir, 'inspector.exe'),
      path.join(Directory.current.path, 'true_specs_core', 'inspector.exe'),
      path.join(
        Directory.current.parent.path,
        'true_specs_core',
        'inspector.exe',
      ),
    ];

    for (final p in possiblePaths) {
      if (File(p).existsSync()) {
        return p;
      }
    }

    // Default path for development
    return path.join(
      Directory.current.parent.path,
      'true_specs_core',
      'cmd',
      'inspector',
      'inspector.exe',
    );
  }

  /// Send a JSON-RPC request to the Go backend
  Future<dynamic> call(String method, dynamic params) async {
    if (_process == null) {
      throw Exception('Go backend not running');
    }

    final id = ++_requestId;
    final request = {
      'jsonrpc': '2.0',
      'method': method,
      'params': params,
      'id': id,
    };

    final completer = Completer<dynamic>();
    _pendingRequests[id] = completer;

    final jsonLine = '${json.encode(request)}\n';
    _process!.stdin.write(jsonLine);
    await _process!.stdin.flush();

    // Timeout after 60 seconds (benchmarks can take time)
    return completer.future.timeout(
      const Duration(seconds: 60),
      onTimeout: () {
        _pendingRequests.remove(id);
        throw TimeoutException('Request timed out: $method');
      },
    );
  }

  void _handleResponse(String line) {
    if (line.isEmpty) return;

    try {
      final response = json.decode(line) as Map<String, dynamic>;
      final id = response['id'] as int?;

      if (id != null && _pendingRequests.containsKey(id)) {
        final completer = _pendingRequests.remove(id)!;

        if (response.containsKey('error') && response['error'] != null) {
          final error = response['error'] as Map<String, dynamic>;
          completer.completeError(Exception(error['message']));
        } else {
          completer.complete(response['result']);
        }
      }
    } catch (e) {
      debugPrint('Error parsing response: $e');
    }
  }

  // Convenience methods for hardware inspection

  Future<Map<String, dynamic>> getCPUInfo() async {
    return Map<String, dynamic>.from(await call('getCPUInfo', null));
  }

  Future<Map<String, dynamic>> getRAMInfo() async {
    return Map<String, dynamic>.from(await call('getRAMInfo', null));
  }

  Future<Map<String, dynamic>> getStorageInfo() async {
    return Map<String, dynamic>.from(await call('getStorageInfo', null));
  }

  Future<Map<String, dynamic>> getBatteryInfo() async {
    return Map<String, dynamic>.from(await call('getBatteryInfo', null));
  }

  Future<Map<String, dynamic>> getGPUInfo() async {
    return Map<String, dynamic>.from(await call('getGPUInfo', null));
  }

  Future<Map<String, dynamic>> runGPUBenchmark() async {
    return Map<String, dynamic>.from(await call('runGPUBenchmark', null));
  }

  Future<Map<String, dynamic>> getDisplayInfo() async {
    return Map<String, dynamic>.from(await call('getDisplayInfo', null));
  }

  Future<Map<String, dynamic>> checkSecurity() async {
    return Map<String, dynamic>.from(await call('checkSecurity', null));
  }

  Future<Map<String, dynamic>> runStorageBenchmark({
    String? targetPath,
    double fileSizeGB = 1.0,
  }) async {
    return Map<String, dynamic>.from(
      await call('runStorageBenchmark', {
        if (targetPath != null) 'targetPath': targetPath,
        'fileSizeGB': fileSizeGB,
      }),
    );
  }

  Future<Map<String, dynamic>> runFullAudit() async {
    return Map<String, dynamic>.from(await call('runFullAudit', null));
  }

  void dispose() {
    stop();
    _statusController.close();
  }
}

/// Singleton instance of the Go bridge
final goBridge = GoBridgeService();
