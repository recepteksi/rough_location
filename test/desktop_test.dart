@TestOn('vm')
library;

import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rough_location/rough_location.dart';
import 'package:rough_location/src/linux_rough_location.dart';
import 'package:rough_location/src/windows_rough_location.dart';

/// GeoClue as its documentation describes it.
class _GeoClue extends DBusObject {
  _GeoClue(super.path, this.deny);

  final bool deny;
  final Map<String, DBusValue> set = <String, DBusValue>{};
  static final DBusObjectPath clientPath = DBusObjectPath('/client');
  static final DBusObjectPath herePath = DBusObjectPath('/here');

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall c) async {
    if (c.name == 'GetClient') {
      return DBusMethodSuccessResponse(<DBusValue>[clientPath]);
    }
    if (deny) {
      return DBusMethodErrorResponse('org.freedesktop.DBus.Error.AccessDenied');
    }
    await emitSignal(
      'org.freedesktop.GeoClue2.Client',
      'LocationUpdated',
      <DBusValue>[DBusObjectPath('/'), herePath],
    );
    return DBusMethodSuccessResponse();
  }

  @override
  Future<DBusMethodResponse> setProperty(
    String interface,
    String name,
    DBusValue value,
  ) async {
    set[name] = value;
    return DBusMethodSuccessResponse();
  }

  @override
  Future<DBusMethodResponse> getProperty(String interface, String name) async =>
      DBusGetPropertyResponse(DBusDouble(name == 'Latitude' ? 40.9 : 29.2));
}

/// A GeoClue that takes every question and never finds anything.
class _Silent extends DBusObject {
  _Silent() : super(DBusObjectPath('/org/freedesktop/GeoClue2/Manager'));

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall c) async =>
      c.name == 'GetClient'
          ? DBusMethodSuccessResponse(<DBusValue>[path])
          : DBusMethodSuccessResponse();

  @override
  Future<DBusMethodResponse> setProperty(
    String interface,
    String name,
    DBusValue value,
  ) async =>
      DBusMethodSuccessResponse();
}

/// The uid is given because dbus cannot look it up on a Mac.
DBusClient _connect(DBusAddress a) =>
    DBusClient(a, authClient: DBusAuthClient(uid: '0'));

void main() {
  // The Linux ones start a D-Bus server, which Windows cannot.
  for (final bool deny in <bool>[false, true]) {
    test('Linux: GeoClue ${deny ? 'refuses' : 'answers'}', testOn: '!windows',
        () async {
      final DBusServer server = DBusServer();
      addTearDown(server.close);
      final DBusAddress address = await server.listenAddress(
        DBusAddress.unix(dir: Directory.systemTemp),
      );
      final DBusClient service = _connect(address);
      addTearDown(service.close);
      final _GeoClue client = _GeoClue(_GeoClue.clientPath, deny);
      await service.registerObject(
        _GeoClue(DBusObjectPath('/org/freedesktop/GeoClue2/Manager'), deny),
      );
      await service.registerObject(client);
      await service.registerObject(_GeoClue(_GeoClue.herePath, deny));
      final LinuxRoughLocation l = LinuxRoughLocation(
        bus: () => _connect(address),
        app: 'board',
      );
      expect(await l.available(), isFalse);
      await service.requestName('org.freedesktop.GeoClue2');
      expect(await l.available(), isTrue);
      final LocationAnswer a = await l.find();
      expect(a, (
        result: deny ? LocationResult.denied : LocationResult.found,
        latitude: deny ? null : 40.9,
        longitude: deny ? null : 29.2,
      ));
      expect(client.set['DesktopId'], const DBusString('board'));
      expect(client.set['RequestedAccuracyLevel'], const DBusUint32(4));
    });
  }

  test('Windows: what PowerShell says is read', () async {
    for (final (String said, LocationResult means)
        in <(String, LocationResult)>[
      ('40.9 29.2\r\n', LocationResult.found),
      ('denied\r\n', LocationResult.denied),
      ('off', LocationResult.off),
      ('unavailable', LocationResult.unavailable),
      ('', LocationResult.unavailable),
    ]) {
      final LocationAnswer a = await WindowsRoughLocation(
        run: (String p, List<String> _) async => ProcessResult(1, 0, said, ''),
      ).find();
      expect(a.result, means);
      expect(a.latitude, means == LocationResult.found ? 40.9 : null);
    }
    expect(
      (await WindowsRoughLocation(
        run: (String p, List<String> a) async => throw ProcessException(p, a),
      ).find())
          .result,
      LocationResult.unavailable,
    );
  });

  test('Linux: a position that never comes ends the wait', testOn: '!windows',
      () async {
    final DBusServer server = DBusServer();
    addTearDown(server.close);
    final DBusAddress address = await server.listenAddress(
      DBusAddress.unix(dir: Directory.systemTemp),
    );
    final DBusClient service = _connect(address);
    addTearDown(service.close);
    await service.registerObject(_Silent());
    await service.requestName('org.freedesktop.GeoClue2');
    final LocationAnswer a = await LinuxRoughLocation(
      bus: () => _connect(address),
      patience: const Duration(milliseconds: 200),
    ).find();
    expect(a.result, LocationResult.unavailable);
  });

  test('Linux: no GeoClue, or no bus at all, is no position',
      testOn: '!windows', () async {
    final DBusServer server = DBusServer();
    addTearDown(server.close);
    final DBusAddress address = await server.listenAddress(
      DBusAddress.unix(dir: Directory.systemTemp),
    );
    for (final DBusAddress a in <DBusAddress>[
      address,
      DBusAddress.unix(path: '${Directory.systemTemp.path}/no-such-bus'),
    ]) {
      final LinuxRoughLocation l =
          LinuxRoughLocation(bus: () => _connect(a), app: 'board');
      expect(await l.available(), isFalse);
      expect((await l.find()).result, LocationResult.unavailable);
    }
  });

  test('Flutter registers it', () async {
    final RoughLocationBackend before = RoughLocationBackend.instance;
    addTearDown(() => RoughLocationBackend.instance = before);
    LinuxRoughLocation.registerWith();
    expect(RoughLocationBackend.instance, isA<LinuxRoughLocation>());
    WindowsRoughLocation.registerWith();
    expect(RoughLocationBackend.instance, isA<WindowsRoughLocation>());
    expect(await RoughLocation.available(), isTrue);
  });

  test('the real PowerShell gives an answer', testOn: 'windows', () async {
    String error = '';
    final LocationAnswer a = await WindowsRoughLocation(
      run: (String p, List<String> args) async {
        final ProcessResult r = await Process.run(p, args);
        error = '${r.stderr}';
        return r;
      },
    ).find();
    expect(error, isEmpty, reason: 'the script itself is right');
    expect(a.latitude != null, a.result == LocationResult.found);
  }, timeout: const Timeout(Duration(minutes: 2)));
}
