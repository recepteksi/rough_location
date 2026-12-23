import CoreLocation
import FlutterMacOS

/// One approximate position from Core Location. The app says why in Info.plist; without that the
/// system would refuse without asking, so `available` is false.
public class RoughLocationPlugin: NSObject, FlutterPlugin, CLLocationManagerDelegate {
  private static let fresh: TimeInterval = 30 * 60
  private var manager: CLLocationManager?
  private var waiting: [FlutterResult] = []
  private var timeout: Timer?

  // The system's own; replaced in tests.
  var infoPlist: (String) -> Any? = Bundle.main.object(forInfoDictionaryKey:)
  var servicesOn: () -> Bool = CLLocationManager.locationServicesEnabled
  var newManager: () -> CLLocationManager = CLLocationManager.init
  var patience: TimeInterval = 20

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "rough_location", binaryMessenger: registrar.messenger)
    registrar.addMethodCallDelegate(RoughLocationPlugin(), channel: channel)
  }

  private var explained: Bool {
    ["NSLocationWhenInUseUsageDescription", "NSLocationUsageDescription"].contains {
      infoPlist($0) != nil
    }
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "available":
      result(explained)
    case "find":
      find(result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func find(_ result: @escaping FlutterResult) {
    guard explained else {
      result(["result": "unavailable"])
      return
    }
    waiting.append(result)
    guard waiting.count == 1 else { return }
    // Asked off the main thread, as Apple wants: it can take a while.
    DispatchQueue.global().async { [servicesOn] in
      let on = servicesOn()
      DispatchQueue.main.async {
        guard on else {
          self.answer(["result": "off"])
          return
        }
        let m = self.newManager()
        m.desiredAccuracy = kCLLocationAccuracyReduced
        self.manager = m
        m.delegate = self  // Calls locationManagerDidChangeAuthorization at once.
      }
    }
  }

  public func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
    guard !waiting.isEmpty, m === manager else { return }
    switch m.authorizationStatus {
    case .notDetermined:
      m.requestWhenInUseAuthorization()  // No time limit while the question is on screen.
    case .denied, .restricted:
      answer(["result": "denied"])
    default:
      if let l = m.location, -l.timestamp.timeIntervalSinceNow < Self.fresh {
        found(l)
        return
      }
      timeout?.invalidate()
      timeout = Timer.scheduledTimer(withTimeInterval: patience, repeats: false) {
        [weak self] _ in self?.answer(["result": "unavailable"])
      }
      m.requestLocation()
    }
  }

  public func locationManager(_ m: CLLocationManager, didUpdateLocations all: [CLLocation]) {
    if let l = all.last { found(l) }
  }

  public func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {
    NSLog("rough_location: \(error)")
    let denied = (error as? CLError)?.code == .denied
    answer(["result": denied ? "denied" : "unavailable"])
  }

  private func found(_ l: CLLocation) {
    answer(["result": "found", "lat": l.coordinate.latitude, "lon": l.coordinate.longitude])
  }

  private func answer(_ a: [String: Any]) {
    timeout?.invalidate()
    timeout = nil
    manager?.delegate = nil
    manager = nil
    let all = waiting
    waiting = []
    all.forEach { $0(a) }
  }
}
