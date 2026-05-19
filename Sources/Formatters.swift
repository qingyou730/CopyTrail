import Foundation

enum AppFormatters {
    static func relativeDateString(for date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: Date())
    }

    static func detailDateString(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .medium
        return formatter.string(from: date)
    }
}

extension Date {
    var relativeText: String {
        AppFormatters.relativeDateString(for: self)
    }

    var detailText: String {
        AppFormatters.detailDateString(for: self)
    }
}
