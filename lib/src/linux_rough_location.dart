import 'dart:async';
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart';

import 'answer.dart';
import 'backend.dart';

/// Linux, through GeoClue, which GNOME, KDE and most desktops ship. The
/// desktop asks the user, or has a switch in its privacy settings.
final class LinuxRoughLocation extends RoughLocationBackend {
  /// The arguments are for tests.
  LinuxRoughLocation({
    DBusClient Function()? bus,
    String? app,
    this.patience = const Duration(seconds: 20),
  })  : _bus = bus ?? DBusClient.system,
        _app = app ?? Platform.resolvedExecutable.split('/').last;

  /// Called by Flutter.
  static void registerWith() =>
      RoughLocationBackend.instance = LinuxRoughLocation();

  static const String _name = 'org.freedesktop.GeoClue2';
  static const String _client = '$_name.Client';
  static const String _location = '$_name.Location';
  static const int _city = 4; // GCLUE_ACCURACY_LEVEL_CITY

  final DBusClient Function() _bus;
  final String _app;

  /// How long a position may take.
  final Duration patience;

  @override
  Future<bool> available() async {
    final DBusClient bus = _bus();
    try {
      return await bus.nameHasOwner(_name) ||
          (await bus.listActivatableNames()).contains(_name);
    } on Exception catch (e) {
      debugPrint('rough_location: no system bus: $e');
      return false;
    } finally {
      await bus.close();
    }
  }

  @override
  Future<LocationAnswer> find() async {
    final DBusClient bus = _bus();
    try {
      return await _ask(bus).timeout(
        patience,
        onTimeout: () => noPosition(LocationResult.unavailable),
      );
    } on DBusMethodResponseException catch (e) {
      debugPrint('rough_location: $e');
      return noPosition(
        e.errorName.endsWith('AccessDenied')
            ? LocationResult.denied
            : LocationResult.unavailable,
      );
    } on Exception catch (e) {
      debugPrint('rough_location: $e');
      return noPosition(LocationResult.unavailable);
    } finally {
      await bus.close(); // GeoClue forgets the client with the connection.
    }
  }

  Future<LocationAnswer> _ask(DBusClient bus) async {
    final DBusRemoteObject manager = DBusRemoteObject(
      bus,
      name: _name,
      path: DBusObjectPath('/org/freedesktop/GeoClue2/Manager'),
    );
    final DBusMethodSuccessResponse made = await manager.callMethod(
      '$_name.Manager',
      'GetClient',
      const <DBusValue>[],
      replySignature: DBusSignature('o'),
    );
    final DBusRemoteObject client = DBusRemoteObject(
      bus,
      name: _name,
      path: made.values.single.asObjectPath(),
    );
    await client.setProperty(_client, 'DesktopId', DBusString(_app));
    await client.setProperty(
      _client,
      'RequestedAccuracyLevel',
      const DBusUint32(_city),
    );
    final Future<DBusSignal> moved = DBusRemoteObjectSignalStream(
      object: client,
      interface: _client,
      name: 'LocationUpdated',
    ).first;
    await client.callMethod(_client, 'Start', const <DBusValue>[]);
    final DBusRemoteObject at = DBusRemoteObject(
      bus,
      name: _name,
      path: (await moved).values.last.asObjectPath(),
    );
    return (
      result: LocationResult.found,
      latitude: (await at.getProperty(_location, 'Latitude')).asDouble(),
      longitude: (await at.getProperty(_location, 'Longitude')).asDouble(),
    );
  }
}
