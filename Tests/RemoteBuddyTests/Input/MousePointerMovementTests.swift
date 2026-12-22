import CoreGraphics
import Foundation
import Testing
@testable import RemoteBuddy

@Suite("Mouse pointer movement actions")
struct MousePointerMovementTests {
    @Test func fourDirectionalActionsMapToTheirDirection() {
        #expect(ButtonAction.mouseMoveUp.mousePointerDirection == .up)
        #expect(ButtonAction.mouseMoveDown.mousePointerDirection == .down)
        #expect(ButtonAction.mouseMoveLeft.mousePointerDirection == .left)
        #expect(ButtonAction.mouseMoveRight.mousePointerDirection == .right)
        #expect(ButtonAction.arrowUp.mousePointerDirection == nil)
        #expect(ButtonAction.scrollUp.mousePointerDirection == nil)
        #expect(ButtonAction.mouseMoveUp.category == .mouse)
        #expect(ButtonAction.mouseMoveDown.category == .mouse)
        #expect(ButtonAction.mouseMoveLeft.category == .mouse)
        #expect(ButtonAction.mouseMoveRight.category == .mouse)
        #expect(MappingActionFilter.visibleCases(for: .up, trigger: .longPress).contains(.mouse))
        #expect(MappingActionFilter.mouse.localizationKey == "button_mapping.action_group.mouse")
        #expect(ButtonAction.mouseMoveUp.shortcutDisplayLabel == "↑")
        #expect(ButtonAction.mouseMoveDown.shortcutDisplayLabel == "↓")
        #expect(ButtonAction.mouseMoveLeft.shortcutDisplayLabel == "←")
        #expect(ButtonAction.mouseMoveRight.shortcutDisplayLabel == "→")
        #expect(ButtonAction.mouseLeftClick.shortcutDisplayLabel == "L")
        #expect(ButtonAction.mouseRightClick.shortcutDisplayLabel == "R")
        #expect(ButtonAction.mouseMiddleClick.shortcutDisplayLabel == "M")
        #expect(ButtonAction.scrollUp.shortcutDisplayLabel == "↑")
        #expect(ButtonAction.scrollDown.shortcutDisplayLabel == "↓")
        #expect(ButtonAction.scrollLeft.shortcutDisplayLabel == "←")
        #expect(ButtonAction.scrollRight.shortcutDisplayLabel == "→")
        #expect(!ConfiguredButtonAction(action: .mouseMoveUp, shortcut: nil).showsActionSuccessFeedback)
    }

    @Test func clickActionsMapToTheirMouseButton() {
        #expect(ButtonAction.mouseLeftClick.mousePointerClickButton == .left)
        #expect(ButtonAction.mouseRightClick.mousePointerClickButton == .right)
        #expect(ButtonAction.mouseMiddleClick.mousePointerClickButton == .middle)
        #expect(ButtonAction.mouseMoveUp.mousePointerClickButton == nil)
        #expect(ButtonAction.mouseLeftClick.mousePointerDirection == nil)
        #expect(ButtonAction.mouseLeftClick.category == .mouse)
        #expect(ButtonAction.mouseRightClick.category == .mouse)
        #expect(ButtonAction.mouseMiddleClick.category == .mouse)
        #expect(!ConfiguredButtonAction(action: .mouseLeftClick, shortcut: nil).showsActionSuccessFeedback)
        #expect(!ConfiguredButtonAction(action: .mouseMiddleClick, shortcut: nil).showsActionSuccessFeedback)
    }

    @Test func wheelActionsMapToScrollDirectionsInTheMouseCategory() {
        #expect(ButtonAction.scrollUp.category == .mouse)
        #expect(ButtonAction.scrollDown.category == .mouse)
        #expect(ButtonAction.scrollLeft.category == .mouse)
        #expect(ButtonAction.scrollRight.category == .mouse)
    }

    @Test func stepRampsUpAndStartsSlow() {
        #expect(MousePointerMovement.stepPoints(atTick: 0) == 2)
        #expect(MousePointerMovement.stepPoints(atTick: 7) == 2)
        #expect(MousePointerMovement.stepPoints(atTick: 8) == 3)
        #expect(MousePointerMovement.stepPoints(atTick: 64) == 10)
        #expect(MousePointerMovement.stepPoints(atTick: 10_000) == 10)
    }

    @Test func injectorPostsSyntheticRelativeMoveAndDeltaFields() throws {
        var posted: [CGEvent] = []
        let result = MousePointerInjector.postMove(
            direction: .up,
            stepPoints: 3,
            currentLocation: { CGPoint(x: 500, y: 500) },
            displayBounds: { [CGRect(x: 0, y: 0, width: 1000, height: 1000)] },
            eventPoster: { posted.append($0) }
        )
        #expect(result)
        let event = try #require(posted.first)
        #expect(event.type == .mouseMoved)
        #expect(event.location == CGPoint(x: 500, y: 497))
        #expect(event.getIntegerValueField(.mouseEventDeltaX) == 0)
        #expect(event.getIntegerValueField(.mouseEventDeltaY) == -3)
        #expect(event.getIntegerValueField(.eventSourceUserData) == KeyboardInjector.syntheticEventMarker)
    }

    @Test func injectorTreatsEdgeAsHandledNoOpWithoutPosting() {
        var posted: [CGEvent] = []
        let result = MousePointerInjector.postMove(
            direction: .right,
            stepPoints: 5,
            currentLocation: { CGPoint(x: 998, y: 500) },
            displayBounds: { [CGRect(x: 0, y: 0, width: 1000, height: 1000)] },
            eventPoster: { posted.append($0) }
        )
        #expect(result)
        #expect(posted.isEmpty)
    }

    @Test func injectorPostsClickDownAndUpAtTheCurrentPointerLocation() throws {
        for (button, downType, upType) in [
            (MousePointerClickButton.left, CGEventType.leftMouseDown, CGEventType.leftMouseUp),
            (MousePointerClickButton.right, CGEventType.rightMouseDown, CGEventType.rightMouseUp),
            (MousePointerClickButton.middle, CGEventType.otherMouseDown, CGEventType.otherMouseUp),
        ] {
            var posted: [CGEvent] = []
            let result = MousePointerInjector.click(
                button: button,
                currentLocation: { CGPoint(x: 123, y: 456) },
                eventPoster: { posted.append($0) }
            )
            #expect(result)
            #expect(posted.count == 2)
            #expect(posted[0].type == downType)
            #expect(posted[1].type == upType)
            #expect(posted.allSatisfy { $0.location == CGPoint(x: 123, y: 456) })
            #expect(posted.allSatisfy { $0.getIntegerValueField(.mouseEventClickState) == 1 })
            #expect(posted.allSatisfy {
                $0.getIntegerValueField(.eventSourceUserData) == KeyboardInjector.syntheticEventMarker
            })
        }
    }

    @Test func keyboardInjectorSendInvokesInjectedPointerMover() {
        var received: [(MousePointerDirection, CGFloat)] = []
        let handled = KeyboardInjector.send(
            .mouseMoveLeft,
            accessibilityTrusted: { true },
            secureInputEnabled: { false },
            mousePointerMover: { direction, step in
                received.append((direction, step))
                return true
            }
        )
        #expect(handled)
        #expect(received.count == 1)
        #expect(received.first?.0 == .left)
        #expect(received.first?.1 == MousePointerMovement.initialStepPoints)
    }

    @Test func keyboardInjectorSendInvokesInjectedClickPoster() {
        var received: [MousePointerClickButton] = []
        let handled = KeyboardInjector.send(
            .mouseRightClick,
            accessibilityTrusted: { true },
            secureInputEnabled: { false },
            mouseClickPoster: { button in
                received.append(button)
                return true
            }
        )
        #expect(handled)
        #expect(received == [.right])
    }

    @Test func keyboardInjectorSendDrivesHorizontalWheelPosterInBothDirections() {
        var received: [Int32] = []
        for action in [ButtonAction.scrollLeft, .scrollRight] {
            let handled = KeyboardInjector.send(
                action,
                accessibilityTrusted: { true },
                secureInputEnabled: { false },
                horizontalScrollPoster: { received.append($0) }
            )
            #expect(handled)
        }
        #expect(received == [KeyboardInjector.scrollLineCount, -KeyboardInjector.scrollLineCount])
    }

    @Test func unitVectorCombinesHeldDirectionsAndCancelsOpposites() {
        let diag = MousePointerMovement.unitVector(for: [.left, .down])
        #expect(abs(diag.x + 1 / sqrt(2.0)) < 0.001)
        #expect(abs(diag.y - 1 / sqrt(2.0)) < 0.001)
        #expect(MousePointerMovement.unitVector(for: [.left, .right]) == .zero)
        #expect(MousePointerMovement.unitVector(for: [.left, .down, .right]) == CGPoint(x: 0, y: 1))
        #expect(MousePointerMovement.unitVector(for: []) == .zero)
    }

    @Test func postScrollWheelCarriesHorizontalDelta() throws {
        var posted: [CGEvent] = []
        KeyboardInjector.postScrollWheel(
            lines: 0,
            horizontalLines: 3,
            session: HIDCompatibleShortcutSession(),
            hardwareFlags: { [] },
            eventPoster: { posted.append($0) }
        )
        let event = try #require(posted.first)
        #expect(event.type == .scrollWheel)
        #expect(event.getIntegerValueField(.scrollWheelEventDeltaAxis2) == 3)
        #expect(event.getIntegerValueField(.scrollWheelEventDeltaAxis1) == 0)
    }
}

@Suite("Long press mouse pointer movement") @MainActor
struct MousePointerMovementMonitorTests {
    private final class Events {
        var moves: [CGPoint] = []
    }

    private func makeMonitor(_ settings: AppSettings, clock: ControlledTestScheduler,
                             events: Events,
                             canUsePermissions: @escaping () -> Bool = { true }) -> HIDRemoteMonitor {
        let profile = UUID()
        let monitor = HIDRemoteMonitor(
            settings: settings,
            profileID: profile,
            scheduler: clock,
            runtimePermissions: canUsePermissions,
            nativeSuppressionAvailable: { true },
            actionPerformer: { _, _, _ in true },
            frontmostBundleIdentifier: { "test.editor" },
            diagnosticLogger: { _ in },
            mousePointerMover: { delta in
                events.moves.append(delta)
                return true
            }
        )
        monitor.connectSimulatedDevice(fingerprint: "mouse-pointer-test", profileID: profile, isSeized: true)
        return monitor
    }

    private func press(_ buttons: [RemoteButton], on monitor: HIDRemoteMonitor) {
        var data = Data()
        for button in buttons {
            let usage = button.hidUsage
            data.append(UInt8(usage & 255))
            data.append(UInt8(usage >> 8))
        }
        monitor.handleSimulatedReport(reportID: 1, data: data)
    }

    private func press(_ button: RemoteButton, on monitor: HIDRemoteMonitor) {
        press([button], on: monitor)
    }

    private func release(_ monitor: HIDRemoteMonitor) {
        monitor.handleSimulatedReport(reportID: 1, data: Data([0, 0]))
    }

    @Test func longPressStartsContinuousMovementAndReleaseStopsIt() throws {
        let settings = AppSettings(defaults: EphemeralUserDefaults())
        settings.setAction(.mouseMoveUp, for: .up, trigger: .longPress)
        let clock = ControlledTestScheduler()
        let events = Events()
        let monitor = makeMonitor(settings, clock: clock, events: events)
        defer { monitor.disconnectSimulatedDevice() }

        press(.up, on: monitor)
        clock.advance(to: 549)
        #expect(events.moves.isEmpty)

        clock.advance(to: 550)
        #expect(events.moves.isEmpty)

        clock.advance(to: 566)
        #expect(events.moves == [CGPoint(x: 0, y: -2)])
        clock.advance(to: 550 + 16 * 64)
        #expect(events.moves.last == CGPoint(x: 0, y: -10))

        let countBeforeRelease = events.moves.count
        release(monitor)
        clock.advance(to: 4_000)
        #expect(events.moves.count == countBeforeRelease)
    }

    @Test func singleClickMouseMoveStartsOnPressWithoutWaitingForLongPress() {
        let settings = AppSettings(defaults: EphemeralUserDefaults())
        settings.setAction(.mouseMoveUp, for: .up)
        let clock = ControlledTestScheduler()
        let events = Events()
        let monitor = makeMonitor(settings, clock: clock, events: events)
        defer { monitor.disconnectSimulatedDevice() }

        #expect(settings.action(for: .up) == .mouseMoveUp)
        press(.up, on: monitor)
        #expect(events.moves.isEmpty)
        clock.advance(to: 16)
        #expect(events.moves == [CGPoint(x: 0, y: -2)])
        clock.advance(to: 32)
        #expect(events.moves.count == 2)

        let countBeforeRelease = events.moves.count
        release(monitor)
        clock.advance(to: 1_000)
        #expect(events.moves.count == countBeforeRelease)
    }

    @Test func everyDirectionStartsItsOwnPointerMovement() {
        let pairs: [(RemoteButton, ButtonAction, MousePointerDirection)] = [
            (.up, .mouseMoveUp, .up),
            (.down, .mouseMoveDown, .down),
            (.left, .mouseMoveLeft, .left),
            (.right, .mouseMoveRight, .right),
        ]
        for (button, action, direction) in pairs {
            let settings = AppSettings(defaults: EphemeralUserDefaults())
            settings.setAction(action, for: button, trigger: .longPress)
            let clock = ControlledTestScheduler()
            let events = Events()
            let monitor = makeMonitor(settings, clock: clock, events: events)
            press(button, on: monitor)
            clock.advance(to: 566)
            #expect(events.moves == [MousePointerMovement.delta(direction: direction, stepPoints: 2)])
            release(monitor)
            monitor.disconnectSimulatedDevice()
        }
    }

    @Test func simultaneousLeftAndDownCombineIntoDiagonalMovement() throws {
        let settings = AppSettings(defaults: EphemeralUserDefaults())
        settings.setAction(.mouseMoveLeft, for: .left, trigger: .longPress)
        settings.setAction(.mouseMoveDown, for: .down, trigger: .longPress)
        let clock = ControlledTestScheduler()
        let events = Events()
        let monitor = makeMonitor(settings, clock: clock, events: events)
        defer { monitor.disconnectSimulatedDevice() }

        press([.left, .down], on: monitor)
        clock.advance(to: 566)
        let unit = MousePointerMovement.unitVector(for: [.left, .down])
        let last = try #require(events.moves.last)
        #expect(abs(last.x - unit.x * 2) < 0.001)
        #expect(abs(last.y - unit.y * 2) < 0.001)
        #expect(abs(hypot(last.x, last.y) - 2) < 0.001)

        clock.advance(to: 566)
        #expect(abs(hypot(events.moves.last!.x, events.moves.last!.y) - 2) < 0.001)

        // Releasing left leaves down-only movement running.
        press(.down, on: monitor)
        let countBefore = events.moves.count
        clock.advance(to: 582)
        #expect(events.moves.count > countBefore)
        #expect(events.moves.last?.x == 0)
        #expect((events.moves.last?.y ?? 0) > 0)
    }

    @Test func oppositeDirectionsCancelUntilOneIsReleased() {
        let settings = AppSettings(defaults: EphemeralUserDefaults())
        settings.setAction(.mouseMoveLeft, for: .left, trigger: .longPress)
        settings.setAction(.mouseMoveRight, for: .right, trigger: .longPress)
        let clock = ControlledTestScheduler()
        let events = Events()
        let monitor = makeMonitor(settings, clock: clock, events: events)
        defer { monitor.disconnectSimulatedDevice() }

        press([.left, .right], on: monitor)
        clock.advance(to: 550)
        clock.advance(to: 600)
        #expect(events.moves.isEmpty)

        press(.left, on: monitor)
        clock.advance(to: 616)
        #expect(events.moves.last?.x == -2)
        #expect(events.moves.last?.y == 0)
    }

    @Test func changingTheLongPressMappingMidHoldCancelsMovement() {
        let settings = AppSettings(defaults: EphemeralUserDefaults())
        settings.setAction(.mouseMoveDown, for: .down, trigger: .longPress)
        let clock = ControlledTestScheduler()
        let events = Events()
        let monitor = makeMonitor(settings, clock: clock, events: events)
        defer { monitor.disconnectSimulatedDevice() }

        press(.down, on: monitor)
        clock.advance(to: 550)
        clock.advance(to: 566)
        #expect(events.moves.count == 1)
        settings.setAction(.escape, for: .down, trigger: .longPress)
        clock.advance(to: 582)
        #expect(events.moves.count == 1)
        clock.advance(to: 1_000)
        #expect(events.moves.count == 1)
    }

    @Test func revokedPermissionsStopAnActivePointerMovement() {
        let settings = AppSettings(defaults: EphemeralUserDefaults())
        settings.setAction(.mouseMoveRight, for: .right, trigger: .longPress)
        let clock = ControlledTestScheduler()
        let events = Events()
        var permissionsValid = true
        let monitor = makeMonitor(settings, clock: clock, events: events,
                                  canUsePermissions: { permissionsValid })
        defer { monitor.disconnectSimulatedDevice() }

        press(.right, on: monitor)
        clock.advance(to: 550)
        clock.advance(to: 566)
        #expect(events.moves.count == 1)
        permissionsValid = false
        clock.advance(to: 582)
        #expect(events.moves.count == 1)
        clock.advance(to: 1_000)
        #expect(events.moves.count == 1)
    }
}
