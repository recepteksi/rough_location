import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter_web_plugins/flutter_web_plugins.dart';
import 'package:web/web.dart' as web;

import 'answer.dart';
import 'backend.dart';

/// The browser's own question (https only).
final class WebRoughLocation extends RoughLocationBackend {
  /// Called by Flutter.
  static void registerWith(Registrar registrar) =>
      RoughLocationBackend.instance = WebRoughLocation();

  static const int _denied = 1; // PERMISSION_DENIED

  @override
  Future<bool> available() async =>
      web.window.isSecureContext && web.window.navigator.has('geolocation');

  @override
  Future<LocationAnswer> find() async {
    if (!await available()) return noPosition(LocationResult.unavailable);
    final Completer<LocationAnswer> c = Completer<LocationAnswer>();
    web.window.navigator.geolocation.getCurrentPosition(
      ((web.GeolocationPosition p) => c.complete((
            result: LocationResult.found,
            latitude: p.coords.latitude,
            longitude: p.coords.longitude,
          ))).toJS,
      ((web.GeolocationPositionError e) => c.complete(
            noPosition(
              e.code == _denied
                  ? LocationResult.denied
                  : LocationResult.unavailable,
            ),
          )).toJS,
      web.PositionOptions(
        enableHighAccuracy: false,
        maximumAge: const Duration(minutes: 30).inMilliseconds,
        timeout: const Duration(seconds: 20).inMilliseconds,
      ),
    );
    return c.future;
  }
}
