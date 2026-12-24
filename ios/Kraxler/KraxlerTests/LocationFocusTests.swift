import CoreLocation
import Testing
@testable import Kraxler

@MainActor
struct LocationFocusTests {
    @Test
    func usesRecentMapReadingOnceWithoutStartingAnotherRequest() {
        let manager = LocationManagerSpy()
        let controller = LocationAuthorizationController(locationManager: manager)
        var latitudes: [Double] = []
        controller.requestCurrentLocation(mapLocation: fix(49, age: 1, accuracy: 25)) {
            latitudes.append($0.coordinate.latitude)
        }
        controller.locationManager(manager, didUpdateLocations: [fix(52)])
        #expect(latitudes == [49])
        #expect(manager.requestCount == 0)
    }

    @Test
    func staleInaccurateAndReducedAccuracyReadingsUseOneShotLocation() {
        let manager = LocationManagerSpy()
        let controller = LocationAuthorizationController(locationManager: manager)
        var calls = 0
        for reading in [fix(52, age: 4), fix(52, accuracy: 26), fix(52, accuracy: -1), fix(91)] {
            controller.requestCurrentLocation(mapLocation: reading) { _ in calls += 1 }
            controller.locationManager(manager, didFailWithError: CLError(.locationUnknown))
        }
        manager.precision = .reducedAccuracy
        controller.requestCurrentLocation(mapLocation: fix(52)) { _ in calls += 1 }
        #expect(calls == 0)
        #expect(manager.requestCount == 5)
        controller.locationManager(manager, didUpdateLocations: [fix(49, accuracy: 1500)])
        #expect(calls == 1)
    }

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
    func revokingAccessCancelsInFlightFocusAndIgnoresPuck() {
        let manager = LocationManagerSpy()
        let controller = LocationAuthorizationController(locationManager: manager)
        var calls = 0
        controller.requestCurrentLocation { _ in calls += 1 }
        manager.access = .denied
        controller.refreshAuthorizationStatus()
        controller.locationManager(manager, didUpdateLocations: [fix(52)])
        controller.requestCurrentLocation(mapLocation: fix(49)) { _ in calls += 1 }
        #expect(controller.accessAction == .openSettings)
        #expect(calls == 0)
        #expect(manager.requestCount == 1)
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

    var precision: CLAccuracyAuthorization = .fullAccuracy
    override var accuracyAuthorization: CLAccuracyAuthorization { precision }
    var access: CLAuthorizationStatus = .authorizedWhenInUse
    override var authorizationStatus: CLAuthorizationStatus { access }

    override func requestLocation() {
        requestCount += 1
    }
}
