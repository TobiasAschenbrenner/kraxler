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
        let regions = bounds.queryRegions
        return try areaRecords()
            .compactMap(\.domainValue)
            .filter { area in
                let coordinate = area.location.coordinate
                return regions.contains { region in
                    (region.west...region.east).contains(coordinate.longitude)
                        && (region.south...region.north).contains(coordinate.latitude)
                }
            }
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
