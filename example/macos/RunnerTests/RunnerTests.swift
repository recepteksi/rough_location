import CoreLocation
import FlutterMacOS
import Testing

@testable import rough_location

/// Core Location with the answers the test chooses.
final class FakeManager: CLLocationManager {
  var status = CLAuthorizationStatus.notDetermined
  var known: CLLocation?
  var asked: [String] = []
  weak var listener: CLLocationManagerDelegate?

  override var authorizationStatus: CLAuthorizationStatus { status }
  override var location: CLLocation? { known }
  override var delegate: CLLocationManagerDelegate? {
    get { listener }
    set {
      listener = newValue
      newValue?.locationManagerDidChangeAuthorization?(self)
    }
  }
  override func requestWhenInUseAuthorization() { asked.append("permission") }
  override func requestLocation() { asked.append("location") }

  func user(_ s: CLAuthorizationStatus) {
    status = s
    listener?.locationManagerDidChangeAuthorization?(self)
  }
}

@MainActor @Suite(.serialized)
struct RunnerTests {
  let plugin = RoughLocationPlugin()
  let system = FakeManager()

  init() {
    let system = system
    plugin.infoPlist = { _ in "The times of prayer of your place" }
    plugin.servicesOn = { true }
    plugin.newManager = { system }
  }

  func place(_ lat: Double, age: TimeInterval = 0) -> CLLocation {
    CLLocation(
      coordinate: CLLocationCoordinate2D(latitude: lat, longitude: 29), altitude: 0,
      horizontalAccuracy: 1000, verticalAccuracy: -1, timestamp: Date(timeIntervalSinceNow: -age))
  }

  func call(_ method: String, _ done: @escaping (Any?) -> Void) {
    plugin.handle(FlutterMethodCall(methodName: method, arguments: nil), result: done)
  }

  /// Asks, lets [then] happen once the question is with the system, and gives the answer.
  func find(_ then: @escaping (FakeManager) -> Void = { _ in }) async -> [String: Any] {
    let answer: Any? = await withCheckedContinuation { c in
      call("find") { c.resume(returning: $0) }
      Task { @MainActor in
        for _ in 0..<200 where system.listener == nil {
          try? await Task.sleep(nanoseconds: 5_000_000)
        }
        if system.listener != nil { then(system) }
      }
    }
    return answer as? [String: Any] ?? [:]
  }

  @Test func withoutAReasonInInfoPlistItIsNotThere() async {
    plugin.infoPlist = { _ in nil }
    call("available") { #expect($0 as? Bool == false) }
    #expect(await find()["result"] as? String == "unavailable")
    plugin.infoPlist = { _ in "why" }
    call("available") { #expect($0 as? Bool == true) }
    call("sing") { #expect($0 as? NSObject == FlutterMethodNotImplemented) }
  }

  @Test func locationSwitchedOff() async {
    plugin.servicesOn = { false }
    #expect(await find()["result"] as? String == "off")
  }

  @Test func askedThenAllowedThenFound() async {
    let a = await find { m in
      #expect(m.asked == ["permission"])
      #expect(m.desiredAccuracy == kCLLocationAccuracyReduced)
      m.known = place(1, age: 3600)  // An hour old: too old.
      m.user(.authorizedAlways)
      #expect(m.asked == ["permission", "location"])
      m.listener?.locationManager?(m, didUpdateLocations: [])
      m.listener?.locationManager?(m, didUpdateLocations: [place(40), place(41)])
    }
    #expect(a["result"] as? String == "found")
    #expect(a["lat"] as? Double == 41)
    #expect(a["lon"] as? Double == 29)
    #expect(system.listener == nil)
  }

  @Test func aFreshPlaceNeedsNoSearch() async {
    system.status = .authorizedAlways
    system.known = place(41, age: 60)
    #expect(await find()["lat"] as? Double == 41)
    #expect(system.asked.isEmpty)
  }

  @Test func refused() async {
    #expect(await find { $0.user(.denied) }["result"] as? String == "denied")
  }

  @Test func errorsAreToldApart() async {
    system.status = .authorizedAlways
    for (code, result) in [(CLError.denied, "denied"), (.locationUnknown, "unavailable")] {
      let a = await find { m in
        m.listener?.locationManager?(m, didFailWithError: CLError(code))
      }
      #expect(a["result"] as? String == result)
    }
  }

  @Test func aPlaceThatNeverComesEndsTheWait() async {
    system.status = .authorizedAlways
    plugin.patience = 0.05
    #expect(await find()["result"] as? String == "unavailable")
  }

  @Test func twoQuestionsAtOnceGetTheSameAnswer() async {
    system.status = .authorizedAlways
    var second: Any?
    call("find") { second = $0 }
    let first = await find { m in
      m.listener?.locationManager?(m, didUpdateLocations: [place(41)])
    }
    #expect(first["lat"] as? Double == 41)
    #expect((second as? [String: Any])?["lat"] as? Double == 41)
    // A late word from the system finds nobody waiting.
    plugin.locationManagerDidChangeAuthorization(system)
  }
}
