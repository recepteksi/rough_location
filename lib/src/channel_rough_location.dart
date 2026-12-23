import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'answer.dart';
import 'backend.dart';

/// Android (Kotlin), iOS and macOS (Swift).
final class ChannelRoughLocation extends RoughLocationBackend {
  static const MethodChannel _channel = MethodChannel('rough_location');

  static bool get _supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS);

  @override
  Future<bool> available() async =>
      _supported && (await _channel.invokeMethod<bool>('available') ?? false);

  @override
  Future<LocationAnswer> find() async {
    final Map<String, Object?>? m = _supported
        ? await _channel.invokeMapMethod<String, Object?>('find')
        : null;
    final LocationResult result =
        LocationResult.values.asNameMap()[m?['result']] ??
            LocationResult.unavailable;
    return switch (m) {
      {'lat': final num lat, 'lon': final num lon}
          when result == LocationResult.found =>
        (
          result: result,
          latitude: lat.toDouble(),
          longitude: lon.toDouble(),
        ),
      _ => noPosition(
          result == LocationResult.found ? LocationResult.unavailable : result,
        ),
    };
  }
}
