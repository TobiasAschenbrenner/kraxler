import Foundation
import Testing
@testable import Kraxler

extension KraxlerTests {
    @Test
    func areaRefreshKeepsTheListVisibleUntilReplacementRoutesArrive() async {
        let loader = AreaRouteLoader()
        let id = Self.offlineArea.id
        let routes = [Self.offlineRoute]
        await loader.load(areaID: id) { routes }
        await loader.load(areaID: id) {
            #expect(loader.routes == routes)
            throw URLError(.timedOut)
        }
        #expect(loader.routes == routes)
        await loader.load(areaID: id) {
            #expect(loader.routes == routes)
            return []
        }
        await loader.load(areaID: id) {
            #expect(loader.state == .loaded([]))
            return routes
        }
        #expect(loader.routes == routes)
    }

    @Test
    func switchingAreasClearsOldRowsAndRejectsLateResponses() async {
        let loader = AreaRouteLoader()
        let id = Self.offlineArea.id
        await loader.load(areaID: id) { [Self.offlineRoute] }
        await loader.load(areaID: id) {
            await loader.load(areaID: "other") {
                #expect(loader.state == .loading)
                return []
            }
            return [Self.offlineRoute]
        }
        #expect(loader.state == .loaded([]))
    }

    @Test
    func initialFailureAndMissingOfflineDownloadsStillShowTheirOwnStates() async {
        let loader = AreaRouteLoader()
        let id = Self.offlineArea.id
        await loader.load(areaID: id) { throw URLError(.timedOut) }
        #expect(loader.state == .failed)
        await loader.load(areaID: id) {
            #expect(loader.state == .loading)
            return [Self.offlineRoute]
        }
        await loader.load(areaID: id, isOffline: true) { throw ClimbingRepositoryError.notAvailableOffline }
        #expect(loader.state == .notAvailableOffline)
    }

    @Test
    func connectionLossDuringAnOnlineRefreshKeepsPreviousRoutes() async {
        let loader = AreaRouteLoader()
        let id = Self.offlineArea.id
        let routes = [Self.offlineRoute]
        await loader.load(areaID: id) { routes }
        await loader.load(areaID: id) { throw ClimbingRepositoryError.notAvailableOffline }
        #expect(loader.routes == routes)
    }
}
