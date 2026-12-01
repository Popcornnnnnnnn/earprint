import AVFoundation
import Foundation

/// Watches the active iOS audio output route to detect whether one of the user's headphones
/// is currently connected/worn — using public `AVAudioSession` APIs with zero extra permissions.
@MainActor
@Observable
final class ActiveAudioRouteMonitor {
    private(set) var activeOutputNames: [String] = []
    @ObservationIgnored var onRouteChange: (([String]) -> Void)?
    @ObservationIgnored nonisolated(unsafe) private var observer: NSObjectProtocol?
    private let readOutputNames: () -> [String]

    /// Debug-only override (`-activeCard <id>`) so Simulator previews can demonstrate the active indicator.
    private let debugActiveCardID: String?

    convenience init() {
        self.init(readOutputNames: Self.currentHeadphoneOutputNames)
    }

    init(readOutputNames: @escaping () -> [String]) {
        self.readOutputNames = readOutputNames
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let idx = args.firstIndex(of: "-activeCard"), idx + 1 < args.count {
            self.debugActiveCardID = args[idx + 1]
        } else {
            self.debugActiveCardID = nil
        }
        #else
        self.debugActiveCardID = nil
        #endif

        refresh()
        observer = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }
    }

    deinit {
        if let observer {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    func refresh() {
        let names = readOutputNames()
        guard activeOutputNames != names else { return }
        activeOutputNames = names
        onRouteChange?(names)
    }

    private static func currentHeadphoneOutputNames() -> [String] {
        let headphonePorts: Set<AVAudioSession.Port> = [
            .bluetoothA2DP, .bluetoothHFP, .bluetoothLE, .headphones, .usbAudio
        ]
        return AVAudioSession.sharedInstance().currentRoute.outputs
            .filter { headphonePorts.contains($0.portType) }
            .map(\.portName)
    }

    func activeMatchedCard(in cards: [HeadphoneCard]) -> HeadphoneCard? {
        if let debugActiveCardID, let debugCard = cards.first(where: { $0.id == debugActiveCardID }) {
            return debugCard
        }
        guard let index = Self.bestMatchIndex(
            in: cards,
            nickname: \.nickname,
            model: \.model,
            activeOutputNames: activeOutputNames
        ) else {
            return nil
        }
        return cards[index]
    }

    func isCurrentlyWorn(_ card: HeadphoneCard, among cards: [HeadphoneCard]) -> Bool {
        if let debugActiveCardID, card.id == debugActiveCardID {
            return true
        }
        return activeOutputNames.contains { name in
            guard let index = Self.bestMatchIndex(in: cards, nickname: \.nickname, model: \.model,
                                                  activeOutputNames: [name]) else { return false }
            return cards[index].id == card.id
        }
    }

    nonisolated static func bestMatchIndex<T>(
        in items: [T],
        nickname: (T) -> String,
        model: (T) -> String,
        activeOutputNames: [String]
    ) -> Int? {
        guard !activeOutputNames.isEmpty else { return nil }
        let outputs = activeOutputNames.map(normalize).filter { !$0.isEmpty }
        guard !outputs.isEmpty else { return nil }

        let nicknames = items.map { normalize(nickname($0)) }
        let models = items.map { normalize(model($0)) }
        var exactIndices: [Int] = []
        var partialOutputs: [String] = []
        for output in outputs {
            let exactNicknames = items.indices.filter { nicknames[$0] == output }
            let exact = exactNicknames.isEmpty ? items.indices.filter { models[$0] == output } : exactNicknames
            if exact.count == 1, let index = exact.first { exactIndices.append(index) }
            if exact.isEmpty { partialOutputs.append(output) }
        }
        if let exact = exactIndices.min() { return exact }

        // 2. Use substring matching only when a single item matches unambiguously.
        let partialIndices = items.indices.filter { index in
            let nick = nicknames[index]
            guard !nick.isEmpty else { return false }
            return partialOutputs.contains { $0.contains(nick) || nick.contains($0) }
        }
        return partialIndices.count == 1 ? partialIndices.first : nil
    }

    nonisolated static func matches(cardNickname: String, cardModel: String, activeOutputNames: [String]) -> Bool {
        guard !activeOutputNames.isEmpty else { return false }
        let nick = normalize(cardNickname)
        let model = normalize(cardModel)
        for rawOutput in activeOutputNames {
            let output = normalize(rawOutput)
            guard !output.isEmpty else { continue }
            if !nick.isEmpty && (output == nick || output.contains(nick) || nick.contains(output)) {
                return true
            }
            if !model.isEmpty && output == model {
                return true
            }
        }
        return false
    }

    nonisolated private static func normalize(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\u{2019}", with: "'")
            .replacingOccurrences(of: "\u{2018}", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }
}
