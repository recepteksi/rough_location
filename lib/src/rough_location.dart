import 'answer.dart';
import 'backend.dart';

/// The approximate position, within some kilometres.
abstract final class RoughLocation {
  static RoughLocationBackend get _b => RoughLocationBackend.instance;

  /// Whether it is worth asking: most phones and computers, few TVs. False
  /// too when the app did not declare what its platform wants (README).
  static Future<bool> available() => _b.available();

  /// Asks for the permission when it is missing, then for the position. Takes
  /// up to twenty seconds after that.
  static Future<LocationAnswer> find() => _b.find();
}
