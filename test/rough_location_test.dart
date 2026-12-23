import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rough_location/rough_location.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Object? answer;
  int calls = 0;

  setUp(() {
    calls = 0;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('rough_location'), (
      MethodCall c,
    ) async {
      calls++;
      return c.method == 'available' ? true : answer;
    });
  });
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('a position', () async {
    answer = <String, Object>{'result': 'found', 'lat': 41, 'lon': 29.5};
    expect(await RoughLocation.find(), (
      result: LocationResult.found,
      latitude: 41.0,
      longitude: 29.5,
    ));
    expect(await RoughLocation.available(), isTrue);
  });

  test('no, off, and answers that make no sense', () async {
    for (final (Object? given, LocationResult read)
        in <(Object?, LocationResult)>[
      (<String, Object>{'result': 'denied'}, LocationResult.denied),
      (<String, Object>{'result': 'off'}, LocationResult.off),
      (<String, Object>{'result': 'found'}, LocationResult.unavailable),
      (<String, Object>{'result': 'x'}, LocationResult.unavailable),
      (null, LocationResult.unavailable),
    ]) {
      answer = given;
      expect((await RoughLocation.find()).result, read);
    }
  });

  test('without a registered platform it is unavailable', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expect(await RoughLocation.available(), isFalse);
    expect((await RoughLocation.find()).result, LocationResult.unavailable);
    expect(calls, 0);
  });

  test('a system that does not answer has no location', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('rough_location'), (_) async => null);
    expect(await RoughLocation.available(), isFalse);
  });
}
