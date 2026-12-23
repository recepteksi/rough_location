@TestOn('browser')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';
import 'package:rough_location/rough_location.dart';
import 'package:rough_location/src/web_rough_location.dart';

void main() {
  test('in a browser that refuses, the answer is no position', () async {
    WebRoughLocation.registerWith(webPluginRegistrar);
    expect(await RoughLocation.available(), isTrue);
    final LocationAnswer a = await RoughLocation.find();
    expect(a.result, isNot(LocationResult.found));
    expect(a.latitude, isNull);
  });
}
