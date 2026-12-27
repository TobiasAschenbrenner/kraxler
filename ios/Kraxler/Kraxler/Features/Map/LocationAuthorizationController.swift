import CoreLocation
import Observation

enum LocationAccessAction: Equatable {
    case requestAuthorization
    case requestLocation
    case openSettings
}

@MainActor
@Observable
final class LocationAuthorizationController: NSObject, CLLocationManagerDelegate {
    private let locationManager: CLLocationManager

    private(set) var authorizationStatus: CLAuthorizationStatus
    private static let maximumLocationAge: TimeInterval = 15
    private static let maximumMapAge: TimeInterval = 3
    private static let maximumMapUncertainty: CLLocationAccuracy = 25
    @ObservationIgnored private var pendingFocus: ((CLLocation) -> Void)?
    @ObservationIgnored private var hasRetried = false

    init(locationManager: CLLocationManager = CLLocationManager()) {
        self.locationManager = locationManager
        authorizationStatus = locationManager.authorizationStatus

        super.init()

        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBest
    }

    var isAuthorized: Bool {
        authorizationStatus == .authorizedAlways
            || authorizationStatus == .authorizedWhenInUse
    }

    var accessAction: LocationAccessAction {
        Self.accessAction(for: authorizationStatus)
    }

    static func accessAction(for status: CLAuthorizationStatus) -> LocationAccessAction {
        switch status {
        case .notDetermined:
            .requestAuthorization
        case .authorizedAlways, .authorizedWhenInUse:
            .requestLocation
        case .denied, .restricted:
            .openSettings
        @unknown default:
            .openSettings
        }
    }

    func refreshAuthorizationStatus() {
        authorizationStatus = locationManager.authorizationStatus
        if !isAuthorized {
            pendingFocus = nil
            lastFix = nil
        }
    }

    func requestAuthorization() {
        guard authorizationStatus == .notDetermined else {
            return
        }

        locationManager.requestWhenInUseAuthorization()
    }

    // Use an authorized fix the map already requested. Opening Search must
    // never prompt for permission, recenter the map or use a stale position.
    func searchLocation(mapLocation: CLLocation?) -> CLLocation? {
        guard isAuthorized else { return nil }
        let puck = locationManager.accuracyAuthorization == .fullAccuracy ? mapLocation : nil
        return [puck, lastFix].compactMap { $0 }.first {
            $0.horizontalAccuracy >= 0 && CLLocationCoordinate2DIsValid($0.coordinate)
                && abs($0.timestamp.timeIntervalSinceNow) < 300
        }
    }

    private var lastFix: CLLocation?

    func requestCurrentLocation(mapLocation: CLLocation? = nil, onLocation: @escaping (CLLocation) -> Void) {
        guard isAuthorized else {
            requestAuthorization()
            return
        }
        guard pendingFocus == nil else { return }

        // A recent, precise puck fix completes the tap. Never request a second
        // camera move, or use a precise fix after the user chose approximate.
        if locationManager.accuracyAuthorization == .fullAccuracy,
           let fix = mapLocation, CLLocationCoordinate2DIsValid(fix.coordinate),
           (0...Self.maximumMapAge).contains(-fix.timestamp.timeIntervalSinceNow),
           (0...Self.maximumMapUncertainty).contains(fix.horizontalAccuracy) {
            onLocation(fix)
            return
        }

        pendingFocus = onLocation
        hasRetried = false
        locationManager.requestLocation()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        refreshAuthorizationStatus()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let focus = pendingFocus, isAuthorized else { return }

        // A one-shot request can deliver a cached fix from before the user travelled.
        let now = Date()
        let currentLocation = locations.last { location in
            location.horizontalAccuracy >= 0
                && CLLocationCoordinate2DIsValid(location.coordinate)
                && abs(location.timestamp.timeIntervalSince(now)) <= Self.maximumLocationAge
        }

        if let currentLocation {
            pendingFocus = nil
            lastFix = currentLocation
            focus(currentLocation)
        } else if !hasRetried {
            hasRetried = true
            manager.requestLocation()
        } else {
            pendingFocus = nil
        }
    }

    func locationManager(_: CLLocationManager, didFailWithError _: Error) {
        pendingFocus = nil
    }
}
