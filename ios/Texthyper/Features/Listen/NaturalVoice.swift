import Foundation
import Observation
import Sentry
import StoreKit
import TexthyperVoice

/// A voice to download, and whether it's on the device.
@MainActor
@Observable
final class NaturalVoice: Identifiable {
    enum Status: Equatable {
        case notInstalled
        /// How far, when the model tells.
        case downloading(Double?)
        /// Downloaded; iOS is compiling it for this device.
        case preparing
        case installed
        case failed
    }

    let id: String
    let name: String
    let detail: String
    private(set) var status: Status
    @ObservationIgnored let model: VoiceModel
    @ObservationIgnored /// Installing or removing, one after the other.
    @ObservationIgnored private var work: Task<Void, Never>?

    init(id: String, name: String, detail: String, model: VoiceModel) {
        self.id = id
        self.name = name
        self.detail = detail
        self.model = model
        status = model.isInstalled ? .installed : .notInstalled
    }

    /// Downloads the voice, which then reads English articles.
    func install() {
        status = .downloading(nil)
        work = Task { [work] in
            await work?.value
            do {
                try Task.checkCancellation()
                try await model.install { fraction in
                    Task { @MainActor in self.downloaded(fraction) }
                }
                status = .installed
                UserDefaults.standard.set(id, forKey: NaturalVoices.choiceKey)
            } catch {
                guard !Task.isCancelled else { return }
                status = .failed
                SentrySDK.capture(error: error)
            }
        }
    }

    func cancelInstallation() {
        work?.cancel()
        status = .notInstalled
    }

    func remove() {
        status = .notInstalled
        work = Task { [work] in
            await work?.value
            try? await model.remove()
        }
    }

    private func downloaded(_ fraction: Double) {
        guard case .downloading = status else { return }
        status = fraction < 1 ? .downloading(fraction) : .preparing
    }
}

/// The natural voices on trial: one of them stays. Until then only
/// TestFlight and debug builds offer them.
@MainActor
@Observable
final class NaturalVoices {
    /// The id of the voice that reads English articles, or `systemChoice`.
    static let choiceKey = "listen.englishVoice"
    static let systemChoice = "system"

    private(set) var offered: [NaturalVoice] = []

    var installed: [NaturalVoice] {
        offered.filter { $0.status == .installed }
    }

    init() {
        Task {
            guard await Self.isTestBuild() else { return }
            offered = [NaturalVoice(id: "teddy", name: "Teddy", detail: "Phonon, 171 MB", model: .phonon)]
            if #available(iOS 27.0, *) {
                offered.append(NaturalVoice(id: "heart", name: "Heart", detail: "Kokoro, 149 MB", model: .kokoro))
            }
        }
    }

    /// The voice to read with, or nil for the system's.
    func voice(for language: String?) -> NaturalVoice? {
        guard language == "en" else { return nil }
        let choice = UserDefaults.standard.string(forKey: Self.choiceKey)
        guard choice != Self.systemChoice else { return nil }
        return installed.first { $0.id == choice } ?? installed.first
    }

    private static func isTestBuild() async -> Bool {
        #if DEBUG
            return true
        #else
            switch try? await AppTransaction.shared {
            case let .verified(transaction), let .unverified(transaction, _): return transaction.environment != .production
            case nil: return false
            }
        #endif
    }
}
