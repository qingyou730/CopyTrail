import AppKit
import Foundation

@MainActor
final class DeviceReporter {
    static let shared = DeviceReporter()

    private let defaults = UserDefaults.standard
    private let installIDKey = "telemetry.installID"
    private let lastReportDateKey = "telemetry.lastReportDate"
    private let lastFingerprintKey = "telemetry.lastFingerprint"

    private init() {}

    func reportIfNeeded(reason: String, settings: AppSettings) {
        guard let endpoint = Self.endpointURL,
              let anonKey = Self.anonKey,
              !anonKey.isEmpty else {
            return
        }

        let snapshot = DeviceSnapshot(reason: reason, settings: settings, installID: installID)
        let fingerprint = snapshot.fingerprint
        let lastReportDate = defaults.object(forKey: lastReportDateKey) as? Date
        let lastFingerprint = defaults.string(forKey: lastFingerprintKey)

        let shouldReport = lastReportDate == nil
            || lastFingerprint != fingerprint
            || Date().timeIntervalSince(lastReportDate ?? .distantPast) >= 24 * 60 * 60

        guard shouldReport else { return }

        Task {
            await send(snapshot: snapshot, endpoint: endpoint, anonKey: anonKey)
        }
    }

    private var installID: UUID {
        if let saved = defaults.string(forKey: installIDKey),
           let uuid = UUID(uuidString: saved) {
            return uuid
        }

        let uuid = UUID()
        defaults.set(uuid.uuidString, forKey: installIDKey)
        return uuid
    }

    private func send(snapshot: DeviceSnapshot, endpoint: URL, anonKey: String) async {
        do {
            var request = URLRequest(url: endpoint)
            request.httpMethod = "POST"
            request.setValue(anonKey, forHTTPHeaderField: "apikey")
            request.setValue("Bearer \(anonKey)", forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("return=minimal", forHTTPHeaderField: "Prefer")
            request.httpBody = try JSONEncoder().encode(snapshot.payload)

            let (_, response) = try await URLSession.shared.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse,
                  (200..<300).contains(httpResponse.statusCode) else {
                return
            }

            defaults.set(Date(), forKey: lastReportDateKey)
            defaults.set(snapshot.fingerprint, forKey: lastFingerprintKey)
        } catch {
            NSLog("CopyTrail device report failed: \(error.localizedDescription)")
        }
    }

    private static var endpointURL: URL? {
        let projectURL = (Bundle.main.object(forInfoDictionaryKey: "SupabaseProjectURL") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let projectURL, !projectURL.isEmpty else { return nil }
        return URL(string: projectURL + "/rest/v1/app_device_reports")
    }

    private static var anonKey: String? {
        (Bundle.main.object(forInfoDictionaryKey: "SupabaseAnonKey") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private struct DeviceSnapshot {
    let payload: DeviceReportPayload
    let fingerprint: String

    @MainActor
    init(reason: String, settings: AppSettings, installID: UUID) {
        let screen = NSScreen.main
        let frame = screen?.frame
        let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let buildNumber = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        let osVersion = ProcessInfo.processInfo.operatingSystemVersionString
        let model = Self.deviceModel()
        let architecture = Self.architecture
        let locale = Locale.current.identifier
        let preferredLanguage = Locale.preferredLanguages.first
        let timezone = TimeZone.current.identifier
        let isFirstLaunch = UserDefaults.standard.object(forKey: "telemetry.lastReportDate") == nil

        payload = DeviceReportPayload(
            appName: "CopyTrail",
            appVersion: appVersion,
            buildNumber: buildNumber,
            installID: installID.uuidString,
            platform: "macOS",
            osVersion: osVersion,
            deviceModel: model,
            architecture: architecture,
            locale: locale,
            preferredLanguage: preferredLanguage,
            timezone: timezone,
            screenWidth: frame.map { Int($0.width) },
            screenHeight: frame.map { Int($0.height) },
            screenScale: screen.map { Double($0.backingScaleFactor) },
            appTheme: settings.theme.rawValue,
            appLanguage: settings.language.rawValue,
            isFirstLaunch: isFirstLaunch,
            metadata: [
                "reason": reason,
                "screen_count": "\(NSScreen.screens.count)"
            ]
        )

        fingerprint = [
            appVersion ?? "",
            buildNumber ?? "",
            osVersion,
            model ?? "",
            architecture,
            locale,
            preferredLanguage ?? "",
            timezone,
            settings.theme.rawValue,
            settings.language.rawValue
        ].joined(separator: "|")
    }

    private static var architecture: String {
        #if arch(arm64)
        "arm64"
        #elseif arch(x86_64)
        "x86_64"
        #else
        "unknown"
        #endif
    }

    private static func deviceModel() -> String? {
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        guard size > 0 else { return nil }

        var buffer = [CChar](repeating: 0, count: size)
        let result = sysctlbyname("hw.model", &buffer, &size, nil, 0)
        guard result == 0 else { return nil }

        if let nullIndex = buffer.firstIndex(of: 0) {
            buffer.removeSubrange(nullIndex...)
        }
        return String(decoding: buffer.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }
}

private struct DeviceReportPayload: Encodable {
    let appName: String
    let appVersion: String?
    let buildNumber: String?
    let installID: String
    let platform: String
    let osVersion: String?
    let deviceModel: String?
    let architecture: String?
    let locale: String?
    let preferredLanguage: String?
    let timezone: String?
    let screenWidth: Int?
    let screenHeight: Int?
    let screenScale: Double?
    let appTheme: String?
    let appLanguage: String?
    let isFirstLaunch: Bool?
    let metadata: [String: String]

    enum CodingKeys: String, CodingKey {
        case appName = "app_name"
        case appVersion = "app_version"
        case buildNumber = "build_number"
        case installID = "install_id"
        case platform
        case osVersion = "os_version"
        case deviceModel = "device_model"
        case architecture
        case locale
        case preferredLanguage = "preferred_language"
        case timezone
        case screenWidth = "screen_width"
        case screenHeight = "screen_height"
        case screenScale = "screen_scale"
        case appTheme = "app_theme"
        case appLanguage = "app_language"
        case isFirstLaunch = "is_first_launch"
        case metadata
    }
}
