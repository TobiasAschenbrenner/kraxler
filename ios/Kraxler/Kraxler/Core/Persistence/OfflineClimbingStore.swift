import CoreLocation
import Foundation
import SwiftData

@MainActor
final class OfflineClimbingStore {
    private let context: ModelContext

    init(modelContainer: ModelContainer) {
        context = ModelContext(modelContainer)
        context.autosaveEnabled = false
    }

    func manifests() throws -> [OfflineAreaManifest] {
        try areaRecords()
            .compactMap(\.manifest)
            .sorted { $0.area.name.localizedStandardCompare($1.area.name) == .orderedAscending }
    }

    func manifest(for areaID: String) throws -> OfflineAreaManifest? {
        try areaRecord(for: areaID)?.manifest
    }

    func save(
        area: ClimbingArea,
        routes: [ClimbingRoute],
        at date: Date = .now,
        dataVersion: Int = OfflineAreaManifest.currentDataVersion,
        topoDownloadID: String? = nil
    ) throws {
        let savedAreaRecord: OfflineAreaRecord

        if let existingRecord = try areaRecord(for: area.id) {
            savedAreaRecord = existingRecord
            savedAreaRecord.update(
                with: area,
                refreshedAt: date,
                dataVersion: dataVersion,
                topoDownloadID: topoDownloadID
            )
            savedAreaRecord.routes.forEach(context.delete)
            savedAreaRecord.routes.removeAll()
        } else {
            savedAreaRecord = OfflineAreaRecord(
                area: area,
                downloadedAt: date,
                refreshedAt: date,
                dataVersion: dataVersion,
                topoDownloadID: topoDownloadID
            )
            context.insert(savedAreaRecord)
        }

        for route in routes {
            let routeRecord = OfflineRouteRecord(route: route, area: savedAreaRecord)
            savedAreaRecord.routes.append(routeRecord)
        }

        do { try context.save() }
        catch { context.rollback(); throw error }
    }

    func remove(areaID: String) throws {
        guard let record = try areaRecord(for: areaID) else {
            return
        }

        context.delete(record)
        do { try context.save() }
        catch { context.rollback(); throw error }
    }

    func areas(in bounds: MapBounds) throws -> [ClimbingArea] {
        try areaRecords().compactMap(\.domainValue).filter { bounds.contains($0.location) }
    }

    func mapRoutes(in bounds: MapBounds) throws -> [MapRoute] {
        var results: [MapRoute] = []
        // The same route may be downloaded with both its sector and its parent.
        var seen = Set<String>()
        let crag = ClimbingArea.AreaType.climbingArea.rawValue
        let records = try areaRecords().sorted { $0.typeRawValue == crag && $1.typeRawValue != crag }
        for record in records {
            guard let area = record.domainValue else { continue }
            let includesArea = bounds.contains(area.location)
            for entry in record.routes {
                guard let route = entry.domainValue,
                      includesArea || bounds.contains(route.location),
                      seen.insert(route.id).inserted else { continue }
                results.append(MapRoute(climbingAreaId: area.id, route: route))
            }
        }
        return results
    }

    func routes(for areaID: String) throws -> [ClimbingRoute] {
        guard let area = try areaRecord(for: areaID) else {
            return []
        }

        return area.routes
            .compactMap(\.domainValue)
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func route(id routeID: String) throws -> ClimbingRoute? {
        var descriptor = FetchDescriptor<OfflineRouteRecord>(
            predicate: #Predicate { $0.routeID == routeID }
        )
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first?.domainValue
    }

    func topoDownloadIDs(for routeID: String) throws -> [String] {
        let descriptor = FetchDescriptor<OfflineRouteRecord>(
            predicate: #Predicate { $0.routeID == routeID }
        )
        return Array(Set(try context.fetch(descriptor).compactMap { $0.area?.topoDownloadID }))
    }

    func search(_ query: String) throws -> SearchResults {
        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)

        let areas = try areaRecords()
            .compactMap(\.domainValue)
            .filter { $0.name.localizedCaseInsensitiveContains(normalizedQuery) }

        let routes = try context.fetch(FetchDescriptor<OfflineRouteRecord>())
            .compactMap(\.domainValue)
            .filter { $0.name.localizedCaseInsensitiveContains(normalizedQuery) }

        return SearchResults(areas: areas, routes: routes)
    }

    private func areaRecords() throws -> [OfflineAreaRecord] {
        try context.fetch(FetchDescriptor<OfflineAreaRecord>())
    }

    private func areaRecord(for areaID: String) throws -> OfflineAreaRecord? {
        var descriptor = FetchDescriptor<OfflineAreaRecord>(
            predicate: #Predicate { $0.areaID == areaID }
        )
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }
}
