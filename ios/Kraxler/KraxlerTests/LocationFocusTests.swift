import CoreLocation
import Testing
@testable import Kraxler

@MainActor
struct LocationFocusTests {
    @Test
    func recentersOnceEvenAfterTravelAndRepeatedTaps() {
        let manager = LocationManagerSpy()
        let controller = LocationAuthorizationController(locationManager: manager)
        var latitudes: [Double] = []
        let focus: (CLLocation) -> Void = { latitudes.append($0.coordinate.latitude) }

        controller.requestCurrentLocation(onLocation: focus)
        controller.locationManager(manager, didUpdateLocations: [fix(52)])
        controller.requestCurrentLocation(onLocation: focus)
        controller.requestCurrentLocation(onLocation: focus)
        #expect(manager.requestCount == 2)
        #expect(latitudes == [52])

        controller.locationManager(manager, didUpdateLocations: [fix(52, age: 3600)])
        #expect(latitudes == [52])
        #expect(manager.requestCount == 3)

        controller.locationManager(manager, didUpdateLocations: [fix(49)])
        controller.locationManager(manager, didUpdateLocations: [fix(48)])
        #expect(latitudes == [52, 49])
    }

    @Test
    func invalidReadingsAndFailuresNeverReplayAnOldPosition() {
        let manager = LocationManagerSpy()
        let controller = LocationAuthorizationController(locationManager: manager)
        var changes = 0

        controller.requestCurrentLocation { _ in changes += 1 }
        controller.locationManager(manager, didUpdateLocations: [fix(52, accuracy: -1)])
        controller.locationManager(manager, didUpdateLocations: [fix(52, age: 120)])
        #expect(manager.requestCount == 2)
        controller.requestCurrentLocation { _ in changes += 1 }
        controller.locationManager(manager, didFailWithError: CLError(.locationUnknown))
        controller.locationManager(manager, didUpdateLocations: [fix(52)])
        #expect(changes == 0)

        controller.requestCurrentLocation { _ in changes += 1 }
        controller.locationManager(manager, didUpdateLocations: [fix(49, accuracy: 1500)])
        #expect(changes == 1)
    }

    private func fix(_ latitude: Double, age: TimeInterval = 0, accuracy: Double = 10) -> CLLocation {
        CLLocation(
            coordinate: .init(latitude: latitude, longitude: 10),
            altitude: 0, horizontalAccuracy: accuracy, verticalAccuracy: 10,
            timestamp: Date().addingTimeInterval(-age)
        )
    }
}

private final class LocationManagerSpy: CLLocationManager {
    private(set) var requestCount = 0

    override var authorizationStatus: CLAuthorizationStatus { .authorizedWhenInUse }

    override func requestLocation() {
        requestCount += 1
    }
}
