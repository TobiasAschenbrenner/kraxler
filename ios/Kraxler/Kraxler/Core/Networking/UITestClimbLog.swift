#if DEBUG
import Foundation

// Access is serialized by CaptureFixtures. No requests reach a real account.
nonisolated struct UITestClimbLog {
    private var statuses: [String: [String: Bool]] = [
        "marie-rose": ["isSaved": true, "isTicked": true],
        "scampi-fritti": ["isSaved": true, "isTicked": false],
        "fight-gravity": ["isSaved": true, "isTicked": false],
    ]

    mutating func seedLibraryRoute(_ id: String) {
        if statuses[id] == nil { statuses[id] = ["isSaved": true, "isTicked": true] }
    }

    func entries(for routes: [[String: Any]]) -> [[String: Any]] {
        routes.compactMap { route in
            guard let id = route["id"] as? String, let flags = statuses[id],
                  flags["isSaved"] == true || flags["isTicked"] == true else { return nil }
            let cuvier = route["areaId"] as? String == "cuvier"
            var entry = state(id)
            entry["route"] = route
            entry["areaName"] = cuvier ? "Cuvier" : "Röthelfels"
            entry["climbingAreaId"] = cuvier ? "cuvier" : "roethelfels"
            return entry
        }
    }

    mutating func status(for request: URLRequest) throws -> [String: Any] {
        guard let id = request.url?.lastPathComponent else { throw URLError(.badURL) }
        if request.httpMethod == "PUT" {
            if ProcessInfo.processInfo.arguments.contains("-ui-test-log-failure") {
                throw URLError(.notConnectedToInternet)
            }
            statuses[id] = try request.fixtureBody()
        }
        return state(id)
    }

    private func state(_ id: String) -> [String: Any] {
        let ticked = statuses[id]?["isTicked"] == true
        var state: [String: Any] = [
            "routeId": id, "isSaved": statuses[id]?["isSaved"] == true, "isTicked": ticked,
        ]
        if ticked { state["tickedAt"] = "2026-12-14T12:30:00.000Z" }
        return state
    }
}

extension URLRequest {
    nonisolated func fixtureBody<Value>() throws -> [String: Value] {
        var data = httpBody ?? Data()
        if let stream = httpBodyStream {
            stream.open()
            defer { stream.close() }
            var buffer = [UInt8](repeating: 0, count: 8192)
            while true {
                let count = stream.read(&buffer, maxLength: buffer.count)
                guard count > 0 else { break }
                data.append(contentsOf: buffer.prefix(count))
            }
        }
        guard let result = try JSONSerialization.jsonObject(with: data) as? [String: Value] else {
            throw URLError(.cannotParseResponse)
        }
        return result
    }
}
#endif
