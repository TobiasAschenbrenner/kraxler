import Foundation

struct EmailVerificationState: Codable, Equatable {
    var replacement: String?
    var sentAt: Date?

    func remaining(at date: Date) -> Int {
        guard let sentAt else { return 0 }
        return Int(min(30, max(0, ceil(sentAt.addingTimeInterval(30).timeIntervalSince(date)))))
    }

    static func isValidAddress(_ email: String) -> Bool {
        email.utf8.count <= 254 && email.wholeMatch(of: #/[^@\s]+@[^@\s.]+(?:\.[^@\s.]+)+/#) != nil
    }

    static func isNewAddress(_ address: String, current: String?) -> Bool {
        let address = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let current, address.caseInsensitiveCompare(current) != .orderedSame else { return false }
        return isValidAddress(address)
    }

    static func key(_ id: String) -> String { "verification.\(id)" }

    func save(for id: String, defaults: UserDefaults?) {
        defaults?.set(try? JSONEncoder().encode(self), forKey: Self.key(id))
    }

    static func restore(for user: AuthenticatedAccount?, defaults: UserDefaults?, now: Date) -> Self {
        guard let user, let data = defaults?.data(forKey: key(user.id)) else { return Self() }
        guard user.provider == .password,
              let value = try? JSONDecoder().decode(Self.self, from: data),
              let date = value.sentAt, (0..<86_400).contains(now.timeIntervalSince(date)),
              user.requiresVerification == (value.replacement == nil),
              value.replacement?.lowercased() != user.email?.lowercased() else {
            defaults?.removeObject(forKey: key(user.id))
            return Self()
        }
        return value
    }
}
