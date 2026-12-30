import CoreLocation
import Foundation
import Testing
@testable import Kraxler

@MainActor
struct SearchDiscoveryTests {
    private func area(_ id: String, longitude: Double = 0) -> ClimbingArea {
        ClimbingArea(id: id, name: id, type: .climbingArea,
                     location: .init(type: "Point", coordinates: [longitude, 0]))
    }

    private func entry(_ id: String, in area: ClimbingArea, grade: String = "V3",
                       discipline: ClimbingRoute.Discipline = .bouldering) -> MapRoute {
        MapRoute(climbingAreaId: area.id, route: ClimbingRoute(
            id: id, areaId: area.id, name: id, location: area.location,
            discipline: discipline,
            grade: .init(system: discipline == .bouldering ? .vScale : .french, value: grade, rank: 7),
            styles: [], lengthMeters: nil, pitches: nil, description: nil
        ))
    }

    @Test
    func nearbyStripAndListShareSixWithoutDroppingDistantRoutesOrHistory() async {
        let crags = (1...14).map { area("site-\($0)") }
        let entries = crags.prefix(6).map { entry($0.id, in: $0, grade: "6a", discipline: .sport) }
            + (1...4).map { entry("b\($0)", in: crags[13]) }
            + [entry("hard", in: crags[13], grade: "V9")]
        let catalog = SearchDiscovery(ordered: crags.map { ($0, nil) }, entries: entries, source: .remote)
        #expect(catalog.nearbyAreas.map(\.area) == Array(crags.prefix(6)))
        let history = SearchHistory.Visit(id: .area(crags[13].id), date: .now, fromMap: true, routeLabel: nil)
        #expect(catalog.recents([history]).first?.id == history.id)

        let preferences = ProfilePreferences(styles: [
            .init(discipline: .bouldering, scale: .fontainebleau, minimum: "6A", maximum: "6B"),
            .init(discipline: .sport, scale: .french, minimum: nil, maximum: nil)
        ])
        let mix = await catalog.suggestedRoutes(for: preferences, excluding: ["b1"])
        #expect(mix.map(\.id) == ["site-1", "b2", "site-2", "b3", "site-3"])
        #expect(!catalog.needsMoreMatches(mix, for: preferences))
        let sparse = await catalog.suggestedRoutes(for: preferences, excluding: ["b1", "b2", "b3"])
        #expect(sparse.map(\.id) == ["site-1", "b4", "site-2", "site-3", "site-4"])
        #expect(catalog.needsMoreMatches(sparse, for: preferences))

        let offline = SearchDiscovery(ordered: crags.map { ($0, nil) }, entries: entries, source: .offline)
        #expect(!offline.needsMoreMatches(sparse, for: preferences))
        #expect(offline.areas.count == 14)
    }

    @Test
    func mixedCragKeepsMinorityDisciplineAndRespectsSingleDiscipline() async {
        let crag = area("mixed")
        let entries = (1...8).map { entry("a\($0)", in: crag, grade: "6a", discipline: .sport) }
            + [entry("b", in: crag), entry("c", in: crag, grade: "6a", discipline: .trad)]
        let catalog = SearchDiscovery(ordered: [(crag, 200)], entries: entries, source: .offline)
        let all = await catalog.suggestedRoutes(for: .init(styles: []), excluding: [])
        #expect(all.map(\.id) == ["a1", "c", "b", "a2", "a3"])
        let trad = ProfilePreferences.Style(discipline: .trad, scale: .french, minimum: nil, maximum: nil)
        let only = await catalog.suggestedRoutes(for: .init(styles: [trad]), excluding: [])
        #expect(only.map(\.id) == ["c"])
    }

    @Test
    func previewRefillsAndHistoryIsPrivatePerAccount() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let history = ProfileStore(accountID: "one", defaults: defaults).searchHistory
        let all = (0..<35).map { area(String($0)) }
        for item in all { history.record(area: item, fromMap: true) }
        #expect(history.visits.count == 30)
        #expect(history.visits.last?.id == .area("5"))
        history.record(area: all[24], fromMap: false)
        #expect(history.visits.first?.id == .area("24"))
        #expect(history.visits.first?.fromMap == false)
        #expect(history.visits.count == 30)
        let catalog = SearchDiscovery(ordered: all.map { ($0, nil) }, entries: [], source: .remote)
        let before = catalog.recents(history.visits)
        history.remove([.area("24")])
        let preview = catalog.recents(history.visits).prefix(SearchHistory.previewLimit)
        #expect(preview.count == 9)
        #expect(preview.last?.id == before[9].id)
        #expect(SearchHistory(accountID: "one", defaults: defaults).visits == history.visits)
        #expect(SearchHistory(accountID: "two", defaults: defaults).visits.isEmpty)
        ProfileStore.erasePreferences(for: "one", from: defaults)
        #expect(SearchHistory(accountID: "one", defaults: defaults).visits.isEmpty)
    }

    @Test
    func offlineClearAndUndoKeepUnavailableHistoryAndDistinctRouteIDs() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let history = SearchHistory(accountID: "test", defaults: defaults)
        let local = area("shared-id")
        let route = entry(local.id, in: local)
        let older = Date.now.addingTimeInterval(-8 * 86400)
        history.record(area: local, fromMap: true, now: older)
        history.record(route: route.route, parentID: local.id)
        for index in 0..<12 { history.record(area: area(String(index)), fromMap: false) }
        let original = history.visits
        let catalog = SearchDiscovery(ordered: [(local, nil)], entries: [route], source: .offline)
        let visible = catalog.recents(original)
        #expect(visible.map(\.id) == [.route(local.id), .area(local.id)])
        #expect(visible.map { $0.visit.isThisWeek() } == [true, false])
        history.remove(Set(visible.map(\.id)))
        #expect(history.visits.count == 12)
        #expect(catalog.recents(history.visits).isEmpty)
        history.restore(visible.map(\.visit))
        #expect(history.visits == original)
        let withoutRoute = SearchDiscovery(ordered: [(local, nil)], entries: [], source: .offline)
        #expect(withoutRoute.recents(original).map(\.id) == [.area(local.id)])
    }

    @Test
    func distanceIsStraightLineAndWindowWrapsAcrossTheDateLine() async throws {
        let areas = [area("A", longitude: -179.9), area("B", longitude: 179.99)]
        let ordered = await SearchDiscovery.orderForDisplay(areas, near: CLLocation(latitude: 0, longitude: 179.995))
        #expect(ordered.map(\.0.id) == ["B", "A"])
        let metres = try #require(ordered.first?.1)
        #expect((550..<560).contains(metres))
        let window = try #require(SearchDiscovery.routeWindow(for: ordered))
        #expect(window.queryRegions.count == 2)
        #expect(areas.allSatisfy { window.contains($0.location) })
        let alphabetical = await SearchDiscovery.orderForDisplay(areas.reversed(), near: nil)
        #expect(alphabetical.map(\.0.id) == ["A", "B"])
        #expect(alphabetical.allSatisfy { $0.1 == nil })
    }

    @Test
    func approximateEquivalenceOnlyWithinSameDisciplineFamily() {
        let boulder = entry("a", in: area("A")).route
        #expect(boulder.matches(.init(gradeSystem: .fontainebleau, gradeMin: "6A", gradeMax: "6A")))
        #expect(!boulder.matches(.init(gradeSystem: .fontainebleau, gradeMin: "6B")))
        #expect(!boulder.matches(.init(gradeSystem: .fontainebleau)))
        #expect(!boulder.matches(.init(gradeSystem: .french, gradeMin: "1")))
        let font = ClimbingRoute.Grade(system: .fontainebleau, value: "6A+", rank: 23)
        #expect(font.matches(scale: .vScale, minimum: "V3", maximum: "V3"))
        #expect(!font.matches(scale: .fontainebleau, minimum: nil, maximum: "6A"))
        let rope = ClimbingRoute.Grade(system: .uiaa, value: "7−", rank: 16)
        #expect(rope.matches(scale: .french, minimum: "6a", maximum: "6b"))
        #expect(!rope.matches(scale: .vScale, minimum: "V0", maximum: nil))
        #expect(!rope.matches(scale: .french, minimum: "bogus", maximum: nil))
    }

    @Test
    func fiveVerticalSuggestionsUsePreferencesNearbyVarietyAndOriginalGrades() async {
        let a = area("A"), b = area("B")
        let routes = (0..<8).map { entry(String($0), in: a) } + [entry("x", in: b), entry("hard", in: a, grade: "V9")]
        let catalog = SearchDiscovery(ordered: [(a, 300), (b, 500)], entries: routes, source: .offline)
        let preference = ProfilePreferences.Style(discipline: .bouldering, scale: .fontainebleau,
                                                  minimum: "6A", maximum: "6A+")
        let suggestions = await catalog.suggestedRoutes(for: .init(styles: [preference]), excluding: ["0"])
        #expect(suggestions.map(\.id) == ["1", "x", "2", "3", "4"])
        #expect(suggestions.allSatisfy { $0.grade == "V3" })
        let other = ProfilePreferences.Style(discipline: .sport, scale: .french, minimum: nil, maximum: nil)
        #expect(await catalog.suggestedRoutes(for: .init(styles: [other]), excluding: []).isEmpty)
        #expect(catalog.areas.first?.rock == ClimbingArea.illustration(id: a.id, discipline: .bouldering))
    }
}

extension KraxlerTests {
    @Test
    func postmarkMatchesAreaArtEvenOnAMinorityRouteAndAfterFiltering() async throws {
        let crag = Self.offlineArea
        let routes = [ClimbingRoute.Discipline.sport, .bouldering, .bouldering].enumerated().map { index, style in
            ClimbingRoute(id: "\(index)", areaId: "sector", name: "Test", location: crag.location,
                          discipline: style, grade: .init(system: .french, value: "6a", rank: 7),
                          styles: [], lengthMeters: nil, pitches: nil, description: nil)
        }
        let entries = routes.map { MapRoute(climbingAreaId: crag.id, route: $0) }
        let calls = ThreadSafeCounter()
        let client = makeClient { request in
            _ = calls.incrementAndGet()
            let data: Data
            switch request.url?.path {
            case "/api/v1/areas": data = try JSONEncoder().encode([crag])
            case "/api/v1/map-routes": data = try JSONEncoder().encode(entries)
            case "/api/v1/areas/area-1/routes":
                data = try JSONEncoder().encode(request.url?.query == nil ? routes : [routes[0]])
            default:
                Issue.record("A ticket should not fetch artwork or route details")
                data = Data("[]".utf8)
            }
            return Self.response(for: request, body: "{\"data\":\(String(decoding: data, as: UTF8.self))}")
        }
        let repository = ClimbingRepository(apiClient: client)
        let standalone = repository.illustration(for: routes[0], parentID: crag.id)
        #expect(standalone == ClimbingArea.illustration(id: crag.id, discipline: .sport))
        #expect(calls.value == 0)
        let catalog = try await repository.discovery(near: nil)
        let rock = try #require(catalog.areas.first?.rock)
        #expect(rock == ClimbingArea.illustration(id: crag.id, discipline: .bouldering))
        #expect(repository.illustration(for: routes[0], parentID: crag.id) == rock)
        let direct = ClimbingRepository(apiClient: client)
        _ = try await direct.routes(for: crag.id)
        _ = try await direct.routes(for: crag.id, filters: RouteFilters(discipline: .sport))
        #expect(direct.illustration(for: routes[0], parentID: crag.id) == rock)
        #expect(calls.value == 4)
    }

    @Test
    func expandsPastSportCragsOnlyWhenNeededAndReusesExpandedSummaries() async throws {
        let areas = (1...65).map { number in
            ClimbingArea(id: String(number), name: "Area \(number)", type: .climbingArea,
                         location: .init(type: "Point", coordinates: [Double(number), 1]))
        }
        let entries = areas.map { area in
            let boulder = (Int(area.id) ?? 0) >= 60
            return MapRoute(climbingAreaId: area.id, route: ClimbingRoute(
                id: "route-\(area.id)", areaId: area.id, name: "Test", location: area.location,
                discipline: boulder ? .bouldering : .sport,
                grade: .init(system: boulder ? .vScale : .french, value: boulder ? "V3" : "6a", rank: 7),
                styles: [], lengthMeters: nil, pitches: nil, description: nil))
        }
        let calls = ThreadSafeCounter()
        let client = makeClient { request in
            let data: Data
            if request.url?.path == "/api/v1/areas" {
                data = try JSONEncoder().encode(areas)
            } else {
                #expect(request.url?.path == "/api/v1/map-routes")
                _ = calls.incrementAndGet()
                let query = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems?.first?.value
                let east = try #require(query?.split(separator: ",").dropFirst(2).first.flatMap { Double($0) })
                data = try JSONEncoder().encode(entries.filter { $0.route.location.coordinate.longitude <= east })
            }
            return Self.response(for: request, body: "{\"data\":\(String(decoding: data, as: UTF8.self))}")
        }
        let repository = ClimbingRepository(apiClient: client)
        let sport = ProfilePreferences.Style(discipline: .sport, scale: .french, minimum: nil, maximum: nil)
        _ = try await repository.discovery(near: nil, preferences: .init(styles: [sport]))
        #expect(calls.value == 1)
        let both = ProfilePreferences(styles: [
            sport, .init(discipline: .bouldering, scale: .vScale, minimum: nil, maximum: nil)
        ])
        var previews: [[String]] = []
        let expanded = try await repository.discovery(near: nil, preferences: both) { nearby in
            #expect(calls.value == 1)
            previews.append(nearby.suggestions.map(\.id))
        }
        #expect(previews == [["route-1", "route-2", "route-3", "route-4", "route-5"]])
        let mix = expanded.suggestions
        #expect(mix.map(\.id) == ["route-1", "route-60", "route-2", "route-61", "route-3"])
        let bouldering = ProfilePreferences(styles: [both.styles[1]])
        let ticked: Set<String> = ["route-60"]
        let cached = try await repository.discovery(near: nil, preferences: bouldering, excluding: ticked)
        let problems = cached.suggestions
        #expect(problems.map(\.id) == ["route-61", "route-62", "route-63", "route-64", "route-65"])
        #expect(calls.value == 2)
    }

    @Test
    func mapPreparesOnlyTheAreaIndexAndSearchSharesIt() async throws {
        let areaCalls = ThreadSafeCounter()
        let routeCalls = ThreadSafeCounter()
        let client = makeClient { request in
            let data: Data
            if request.url?.path == "/api/v1/areas" {
                _ = areaCalls.incrementAndGet()
                data = try JSONEncoder().encode([Self.offlineArea])
            } else {
                #expect(request.url?.path == "/api/v1/map-routes")
                _ = routeCalls.incrementAndGet()
                data = try JSONEncoder().encode([MapRoute(climbingAreaId: Self.offlineArea.id, route: Self.offlineRoute)])
            }
            return Self.response(for: request, body: "{\"data\":\(String(decoding: data, as: UTF8.self))}")
        }
        let monitor = ConnectivityMonitor()
        let repository = ClimbingRepository(apiClient: client, connectivity: monitor)
        monitor.update(isConnected: false)
        await repository.prepareSearchAreas()
        #expect(areaCalls.value == 0)
        monitor.update(isConnected: true)
        async let first: Void = repository.prepareSearchAreas()
        async let second: Void = repository.prepareSearchAreas()
        _ = await (first, second)
        #expect(areaCalls.value == 1)
        #expect(routeCalls.value == 0)
        let catalog = try await repository.discovery(near: nil)
        #expect(catalog.suggestions.first?.id == Self.offlineRoute.id)
        #expect(areaCalls.value == 1)
        #expect(routeCalls.value == 1)
    }

    @Test
    func firstSearchShowsAreasAndRecentRoutesBeforeSummariesAndReusesIndexOnRetry() async throws {
        let areaCalls = ThreadSafeCounter()
        let routeCalls = ThreadSafeCounter()
        let client = makeClient { request in
            let data: Data
            if request.url?.path == "/api/v1/areas" {
                _ = areaCalls.incrementAndGet()
                data = try JSONEncoder().encode([Self.offlineArea])
            } else {
                #expect(request.url?.path == "/api/v1/map-routes")
                if routeCalls.incrementAndGet() == 1 { throw URLError(.timedOut) }
                data = try JSONEncoder().encode([MapRoute(climbingAreaId: Self.offlineArea.id, route: Self.offlineRoute)])
            }
            return Self.response(for: request, body: "{\"data\":\(String(decoding: data, as: UTF8.self))}")
        }
        let repository = ClimbingRepository(apiClient: client)
        let visit = SearchHistory.Visit(id: .route(Self.offlineRoute.id), date: .now, fromMap: false,
                                        routeLabel: .init(name: "Recent", grade: "V3", areaID: Self.offlineArea.id))
        var preview: SearchDiscovery?
        do {
            _ = try await repository.discovery(near: nil) { partial in
                #expect(routeCalls.value == 0)
                preview = partial
            }
            Issue.record("The first route request should time out")
        } catch {
            #expect((error as? URLError)?.code == .timedOut)
        }
        let partial = try #require(preview)
        #expect(partial.nearbyAreas.map(\.area) == [Self.offlineArea])
        #expect(partial.recents([visit]).first?.id == visit.id)
        #expect(partial.suggestions.isEmpty)
        let complete = try await repository.discovery(near: nil)
        #expect(complete.suggestions.map(\.id) == [Self.offlineRoute.id])
        _ = try await repository.discovery(near: nil) { _ in
            Issue.record("A warm search should go straight to the complete catalog")
        }
        #expect(areaCalls.value == 1)
        #expect(routeCalls.value == 2)
    }

    @Test
    func discoveryCachesSummariesButNeverUsesAnOnlineResultAfterDisconnect() async throws {
        let calls = ThreadSafeCounter()
        let client = makeClient { request in
            _ = calls.incrementAndGet()
            let data: Data
            switch request.url?.path {
            case "/api/v1/areas":
                data = try JSONEncoder().encode([Self.offlineArea])
            case "/api/v1/map-routes":
                #expect(request.url?.query?.contains("bbox=-180") == false)
                data = try JSONEncoder().encode([MapRoute(climbingAreaId: Self.offlineArea.id, route: Self.offlineRoute)])
            case "/api/v1/areas/area-1/routes":
                #expect(request.url?.query == nil)
                data = try JSONEncoder().encode([Self.offlineRoute])
            default:
                Issue.record("Discovery should not load route details or topos")
                data = Data("[]".utf8)
            }
            return Self.response(for: request, body: "{\"data\":\(String(decoding: data, as: UTF8.self))}")
        }
        let monitor = ConnectivityMonitor()
        monitor.update(isConnected: true)
        let repository = ClimbingRepository(apiClient: client, connectivity: monitor)
        let catalog = try await repository.discovery(near: nil)
        #expect(catalog.source == .remote)
        #expect(catalog.areas.first?.metres == nil)
        let located = try await repository.discovery(near: CLLocation(latitude: 48, longitude: 2))
        #expect(located.areas.first?.metres != nil)
        #expect(calls.value == 2)
        let filters = RouteFilters(gradeSystem: .vScale, gradeMin: "V3", gradeMax: "V3")
        #expect(try await repository.routes(for: Self.offlineArea.id, filters: filters).value == [Self.offlineRoute])
        monitor.update(isConnected: false)
        let offline = try await repository.discovery(near: nil) { _ in
            Issue.record("An offline search should never show the remote preview")
        }
        #expect(offline.source == .offline)
        #expect(offline.areas.isEmpty)
        #expect(calls.value == 3)
        monitor.update(isConnected: true)
        _ = try await repository.discovery(near: nil)
        #expect(calls.value == 5)
    }
}
