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

    func mapRoutes(in bounds: MapBounds, allowed: Set<String>? = nil) throws -> [MapRoute] {
        var results: [MapRoute] = []
        // The same route may be downloaded with both its sector and its parent.
        var seen = Set<String>()
        let crag = ClimbingArea.AreaType.climbingArea.rawValue
        let records = try areaRecords().sorted { $0.typeRawValue == crag && $1.typeRawValue != crag }
        for record in records {
            guard allowed?.contains(record.areaID) != false, let area = record.domainValue else { continue }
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

    func route(id routeID: String, allowed: Set<String>? = nil) throws -> ClimbingRoute? {
        try records(for: routeID, allowed: allowed).first?.domainValue
    }

    func topoDownloadIDs(for routeID: String, allowed: Set<String>? = nil) throws -> [String] {
        let routes = try records(for: routeID, allowed: allowed)
        return Array(Set(routes.compactMap { $0.area?.topoDownloadID }))
    }

    private func records(for id: String, allowed: Set<String>?) throws -> [OfflineRouteRecord] {
        let request = FetchDescriptor<OfflineRouteRecord>(predicate: #Predicate { $0.routeID == id })
        return try context.fetch(request).filter { row in
            guard let allowed else { return true }
            guard let area = row.area else { return false }
            return allowed.contains(area.areaID)
        }
    }

    func area(containing routeID: String, allowed: Set<String>?) throws -> ClimbingArea? {
        let areas = try records(for: routeID, allowed: allowed).compactMap { $0.area?.domainValue }
        return areas.first { $0.type == .climbingArea } ?? areas.first
    }

    func search(_ query: String, allowed: Set<String>? = nil) throws -> SearchResults {
        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)

        let areas = try areaRecords()
            .filter { allowed?.contains($0.areaID) != false }
            .compactMap(\.domainValue)
            .filter { $0.name.localizedCaseInsensitiveContains(normalizedQuery) }

        var parents: [String: ClimbingArea] = [:]
        var routes: [ClimbingRoute] = []
        for record in try context.fetch(FetchDescriptor<OfflineRouteRecord>()) {
            guard record.name.localizedCaseInsensitiveContains(normalizedQuery),
                  let parent = record.area?.domainValue, allowed?.contains(parent.id) != false else { continue }
            if parents[record.routeID] == nil {
                guard let route = record.domainValue else { continue }
                routes.append(route)
                parents[record.routeID] = parent
            } else if parent.type == .climbingArea {
                parents[record.routeID] = parent
            }
        }
        return SearchResults(areas: areas, routes: routes, downloadedParents: parents)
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
