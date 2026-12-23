# rough_location

"Use my location" for apps that need the town, not the street: one question, one answer.

## Install
```yaml
dependencies:
  rough_location:
    git: https://github.com/recepteksi/rough_location.git
```
```dart
import 'package:rough_location/rough_location.dart';
```

## Quick start
```dart
if (await RoughLocation.available()) {
  final answer = await RoughLocation.find(); // asks for the permission when needed
  if (answer.result == LocationResult.found) print('${answer.latitude}, ${answer.longitude}');
}
```

`find` never throws. Its `result` says how it ended:

| | Say to the user |
|---|---|
| `found` | nothing, use `latitude` and `longitude` |
| `denied` | they said no: offer a list to pick from |
| `off` | location is switched off in the device's settings |
| `unavailable` | no position came, or this device has none |

- Approximate only, to some kilometres. A recent position answers at once; else up to 20 seconds.
- Nothing runs in the background and nothing is sent anywhere by this package.

## Platforms
| | From | You declare |
|---|---|---|
| Android 7+ | LocationManager, no Play services | nothing |
| iOS 15+ | Core Location | `NSLocationWhenInUseUsageDescription` in Info.plist |
| macOS 12+ | Core Location | the same, and the entitlement `com.apple.security.personal-information.location` |
| Web | the browser (https) | nothing |
| Windows 10+ | .NET location, by PowerShell | nothing; location must be on in the settings |
| Linux | GeoClue 2 | nothing |

`available()` is false when the declaration is missing, so nobody is asked in vain.

For exact positions, tracking or distances use [`geolocator`](https://pub.dev/packages/geolocator).

## Tested
Every push runs all tests on Linux, Windows, macOS, a browser and Android 7 to 16 and an iPhone simulator, and fails when a line of
Dart, Kotlin or Swift was not run. (Browser code cannot be measured; it has a test for each way through it.)
Also by hand: a TV emulator with Android 14 and a set position. In the tests Core Location, GeoClue and the browser's
answer are stand-ins; not yet on real Windows and Linux desktops.

## Example
[`example/`](example) is a small app to run and copy from.

## Licence
MIT
