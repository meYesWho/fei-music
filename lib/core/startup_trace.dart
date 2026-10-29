import 'package:flutter/foundation.dart';

/// Profile/debug-only timings; never logs account or response data.
Future<T> traceStartup<T>(String phase, Future<T> Function() operation) async {
  if (kReleaseMode) return operation();
  final stopwatch = Stopwatch()..start();
  try {
    return await operation();
  } finally {
    debugPrint('[Startup] $phase: ${stopwatch.elapsedMilliseconds} ms');
  }
}
