import 'dart:io';

import 'package:flutter/foundation.dart';

import 'answer.dart';
import 'backend.dart';

/// Starts a program; replaced in tests.
typedef Run = Future<ProcessResult> Function(String program, List<String> args);

/// Windows, through the location part of the .NET Framework every Windows has.
final class WindowsRoughLocation extends RoughLocationBackend {
  /// [run] is for tests.
  WindowsRoughLocation({Run? run}) : _run = run ?? Process.run;

  /// Called by Flutter.
  static void registerWith() =>
      RoughLocationBackend.instance = WindowsRoughLocation();

  final Run _run;

  static const String _script = r'''
Add-Type -AssemblyName System.Device
$w = New-Object System.Device.Location.GeoCoordinateWatcher
[void]$w.TryStart($false, [TimeSpan]::FromSeconds(20))
$end = (Get-Date).AddSeconds(20)
while ((Get-Date) -lt $end -and $w.Permission -ne 'Denied' -and $w.Status -ne 'Disabled' -and $w.Position.Location.IsUnknown) { Start-Sleep -Milliseconds 200 }
$l = $w.Position.Location
if ($w.Permission -eq 'Denied') { 'denied' }
elseif ($w.Status -eq 'Disabled') { 'off' }
elseif ($l.IsUnknown) { 'unavailable' }
else { [string]::Format([Globalization.CultureInfo]::InvariantCulture, '{0} {1}', $l.Latitude, $l.Longitude) }
''';

  @override
  Future<bool> available() async => true;

  @override
  Future<LocationAnswer> find() async {
    final String said;
    try {
      final ProcessResult r = await _run('powershell', <String>[
        '-NoProfile', '-NonInteractive', '-Command', _script, //
      ]);
      said = r.exitCode == 0 ? '${r.stdout}'.trim() : '';
      if (said.isEmpty) debugPrint('rough_location: ${r.exitCode} ${r.stderr}');
    } on ProcessException catch (e) {
      debugPrint('rough_location: $e');
      return noPosition(LocationResult.unavailable);
    }
    final List<double> at =
        said.split(' ').map(double.tryParse).whereType<double>().toList();
    if (at.length == 2) {
      return (
        result: LocationResult.found,
        latitude: at.first,
        longitude: at.last,
      );
    }
    return noPosition(switch (said) {
      'denied' => LocationResult.denied,
      'off' => LocationResult.off,
      _ => LocationResult.unavailable,
    });
  }
}
