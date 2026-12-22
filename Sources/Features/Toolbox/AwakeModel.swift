import IOKit.pwr_mgt
import NesosKit
import SwiftUI

@MainActor
@Observable
final class AwakeModel {
    enum Mode: Equatable {
        case off
        case until(Date)
        case always
    }

    static let tint = Color(red: 1, green: 0.72, blue: 0.35)

    private(set) var mode = Mode.off
    @ObservationIgnored var context: IslandContext?
    @ObservationIgnored var page: AnyView?
    @ObservationIgnored private var assertion = IOPMAssertionID(0)
    @ObservationIgnored private var expiry: Task<Void, Never>?

    var isOn: Bool { mode != .off }

    func toggle() {
        set(isOn ? .off : .always)
    }

    func keepAwake(for minutes: Int) {
        set(.until(.now.addingTimeInterval(Double(minutes) * 60)))
    }

    func set(_ mode: Mode) {
        expiry?.cancel()
        self.mode = mode
        if mode == .off {
            release()
            context?.dismiss("awake")
            return
        }
        if assertion == 0 {
            IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                "Nesos keeps the Mac awake" as CFString,
                &assertion
            )
        }
        if case .until(let end) = mode {
            expiry = Task { [weak self] in
                try? await Task.sleep(for: .seconds(end.timeIntervalSinceNow))
                guard !Task.isCancelled else { return }
                self?.set(.off)
            }
        }
        context?.present(.awake(self))
        Feedback.play(.tick)
    }

    private func release() {
        guard assertion != 0 else { return }
        IOPMAssertionRelease(assertion)
        assertion = 0
    }
}

private extension IslandActivity {
    static func awake(_ model: AwakeModel) -> Self {
        IslandActivity(key: "awake", priority: .low, accent: AwakeModel.tint, compactWidth: 54) {
            Image(systemName: "cup.and.saucer.fill").foregroundStyle(AwakeModel.tint)
        } trailing: {
            Group {
                switch model.mode {
                case .until(let end):
                    Text(timerInterval: Date.now...max(end, .now), countsDown: true)
                default:
                    Image(systemName: "infinity")
                }
            }
            .foregroundStyle(AwakeModel.tint)
            .frame(maxWidth: .infinity, alignment: .trailing)
        } expanded: {
            model.page
        }
        .onStop { model.set(.off) }
        .hiddenOnLockScreen()
    }
}
