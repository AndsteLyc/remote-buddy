import CoreGraphics
import Foundation

@MainActor
final class HIDMousePointerMovementState {
    struct Source {
        let button: RemoteButton
        let action: ButtonAction
        let direction: MousePointerDirection
        let applicationScope: ApplicationOverrideScope
        let trigger: ButtonTrigger
    }

    var sources: [UInt16: Source] = [:]
    var timer: HIDRemoteScheduledTask?
    var token: UUID?
    var tick: UInt64 = 0
    var mover: (CGPoint) -> Bool = { MousePointerInjector.postMove(delta: $0) }
}

extension HIDRemoteMonitor {
    func cancelMousePointerMovement(for usage: UInt16) {
        mousePointerMovement.sources.removeValue(forKey: usage)
        if mousePointerMovement.sources.isEmpty {
            mousePointerMovement.timer?.cancel()
            mousePointerMovement.timer = nil
            mousePointerMovement.token = nil
            mousePointerMovement.tick = 0
        }
        if let button = RemoteButton.usageMap[usage] {
            clearCapturedApplicationScopeIfIdle(for: button)
        }
    }

    func cancelAllMousePointerMovements() {
        mousePointerMovement.timer?.cancel()
        mousePointerMovement.timer = nil
        mousePointerMovement.token = nil
        mousePointerMovement.tick = 0
        mousePointerMovement.sources.removeAll()
    }

    /// One shared timer combines all directions held by active mouse-move
    /// actions into a single normalized movement vector.
    func startMousePointerMovement(
        for button: RemoteButton,
        action: ButtonAction,
        applicationScope: ApplicationOverrideScope,
        trigger: ButtonTrigger
    ) {
        let usage = button.hidUsage
        guard let direction = action.mousePointerDirection else { return }
        mousePointerMovement.sources[usage] = HIDMousePointerMovementState.Source(
            button: button,
            action: action,
            direction: direction,
            applicationScope: applicationScope,
            trigger: trigger
        )
        if mousePointerMovement.timer == nil {
            let token = UUID()
            mousePointerMovement.token = token
            mousePointerMovement.tick = 1
            mousePointerMovement.timer = scheduler.schedule(
                afterMilliseconds: MousePointerMovement.tickMilliseconds,
                repeatingEveryMilliseconds: MousePointerMovement.tickMilliseconds
            ) { [weak self] in
                guard let self, self.mousePointerMovement.token == token else { return }
                self.advanceMousePointerMovement()
            }
        }
    }

    private func advanceMousePointerMovement() {
        guard !mousePointerMovement.sources.isEmpty else {
            cancelAllMousePointerMovements()
            return
        }
        guard runtimePermissionsAreValid() else {
            releaseForRevokedPermissions()
            return
        }
        for (usage, source) in Array(mousePointerMovement.sources) {
            guard activeUsages.contains(usage),
                  isMappingDeliverySafe(for: source.button)
            else {
                cancelMousePointerMovement(for: usage)
                continue
            }
            let configured = settings.configuredAction(
                for: source.button,
                trigger: source.trigger,
                profileID: profileID,
                applicationScope: source.applicationScope
            )
            guard configured.action == source.action,
                  allowsDeliveryInCurrentFrontmostApplication(
                      for: source.button,
                      trigger: source.trigger,
                      capturedScope: source.applicationScope,
                      resolvedAction: configured
                  )
            else {
                cancelMousePointerMovement(for: usage)
                continue
            }
        }
        let directions = mousePointerMovement.sources.values.map(\.direction)
        guard !directions.isEmpty else { return }
        let unit = MousePointerMovement.unitVector(for: directions)
        guard unit != .zero else {
            mousePointerMovement.tick &+= 1
            return
        }
        let step = MousePointerMovement.stepPoints(atTick: mousePointerMovement.tick)
        guard mousePointerMovement.mover(CGPoint(x: unit.x * step, y: unit.y * step)) else {
            cancelAllMousePointerMovements()
            return
        }
        mousePointerMovement.tick &+= 1
    }

    /// Handles a direction key mapped to mouse-move on its press edge.
    /// Returns true when the press was consumed and must not continue as a tap action.
    func handleMousePointerDirectionPress(
        for button: RemoteButton,
        action: ButtonAction,
        applicationScope: ApplicationOverrideScope
    ) -> Bool {
        guard action.mousePointerDirection != nil else { return false }
        guard performConfiguredAction(
            for: button,
            trigger: .singleClick,
            applicationScope: applicationScope,
            deliverAction: false
        ) else { return true }
        startMousePointerMovement(
            for: button,
            action: action,
            applicationScope: applicationScope,
            trigger: .singleClick
        )
        return true
    }

    /// Runs a gesture-recognizer trigger. Mouse-move actions are held pointer
    /// controls, so their long press starts the shared movement timer instead
    /// of delivering a one-shot action.
    func performGestureAction(for button: RemoteButton, trigger: ButtonTrigger) -> Bool {
        let captured = capturedOrCurrentApplicationScope(for: button)
        let applicationScope = ApplicationOverrideScope.fixed(captured.bundleIdentifier)
        let configuredAction = settings.configuredAction(
            for: button,
            trigger: .longPress,
            profileID: profileID,
            applicationScope: applicationScope
        ).action
        if trigger == .longPress, configuredAction.mousePointerDirection != nil {
            guard performConfiguredAction(
                for: button,
                trigger: trigger,
                applicationScope: applicationScope,
                deliverAction: false
            ) else { return false }
            startMousePointerMovement(
                for: button,
                action: configuredAction,
                applicationScope: applicationScope,
                trigger: trigger
            )
            return true
        }
        return performConfiguredAction(
            for: button,
            trigger: trigger,
            applicationScope: applicationScope
        )
    }
}
