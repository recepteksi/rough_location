@TestOn('browser')
library;

import 'dart:js_interop';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';
import 'package:rough_location/rough_location.dart';
import 'package:rough_location/src/web_rough_location.dart';

@JS('eval')
external JSAny? _js(String code);

void _browserAnswers(String body) => _js(
    "Object.defineProperty(navigator, 'geolocation', {configurable: true,"
    "value: {getCurrentPosition: (ok, no, o) => { window.o = o; $body }}})");

/// `flutter test --coverage` cannot measure browser code: each way through
/// `web_rough_location.dart` has its own test here.
void main() {
  setUp(() {
    _js("window.secure = Object.getOwnPropertyDescriptor(window, 'isSecureContext')");
    WebRoughLocation.registerWith(webPluginRegistrar);
  });
  tearDown(() => _js("delete navigator.geolocation;"
      "Object.defineProperty(window, 'isSecureContext', window.secure)"));

  test('a position, asked for without the exact one', () async {
    _browserAnswers('ok({coords: {latitude: 41.5, longitude: 29.25}})');
    expect(await RoughLocation.available(), isTrue);
    final LocationAnswer a = await RoughLocation.find();
    expect(
      (a.result, a.latitude, a.longitude),
      (LocationResult.found, 41.5, 29.25),
    );
    expect((_js('o.enableHighAccuracy')! as JSBoolean).toDart, isFalse);
    expect((_js('o.timeout')! as JSNumber).toDartInt, 20000);
  });

  test('the user says no, or there is no position', () async {
    for (final (int code, LocationResult result) in <(int, LocationResult)>[
      (1, LocationResult.denied),
      (2, LocationResult.unavailable),
      (3, LocationResult.unavailable),
    ]) {
      _browserAnswers('no({code: $code, message: ""})');
      final LocationAnswer a = await RoughLocation.find();
      expect((a.result, a.latitude), (result, null));
    }
  });

  test('a page without https is not asked at all', () async {
    _browserAnswers('throw 1');
    _js("Object.defineProperty(window, 'isSecureContext',"
        "{configurable: true, value: false})");
    expect(await RoughLocation.available(), isFalse);
    expect((await RoughLocation.find()).result, LocationResult.unavailable);
  });
}
