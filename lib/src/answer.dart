/// How a question ended.
enum LocationResult {
  /// With a position.
  found,

  /// The user said no.
  denied,

  /// Location is switched off in the device's settings.
  off,

  /// No position came, or this device or platform has none.
  unavailable,
}

/// The answer of `RoughLocation.find`; [latitude] and [longitude] are set only
/// when it was found.
typedef LocationAnswer = ({
  LocationResult result,
  double? latitude,
  double? longitude,
});

/// The answer without a position.
LocationAnswer noPosition(LocationResult result) =>
    (result: result, latitude: null, longitude: null);
