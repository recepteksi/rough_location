import 'answer.dart';
import 'channel_rough_location.dart';

/// What a platform implements; `RoughLocation` documents the methods.
abstract class RoughLocationBackend {
  /// The one in use; Flutter registers the right one at start.
  static RoughLocationBackend instance = ChannelRoughLocation();

  /// See `RoughLocation.available`.
  Future<bool> available();

  /// See `RoughLocation.find`.
  Future<LocationAnswer> find();
}
