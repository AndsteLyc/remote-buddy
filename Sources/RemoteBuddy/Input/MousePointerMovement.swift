import CoreGraphics
import Foundation

enum MousePointerDirection: Equatable, Sendable {
    case up
    case down
    case left
    case right
}

enum MousePointerClickButton: Equatable, Sendable {
    case left
    case right
    case middle
}

extension ButtonAction {
    var mousePointerDirection: MousePointerDirection? {
        switch self {
        case .mouseMoveUp: return .up
        case .mouseMoveDown: return .down
        case .mouseMoveLeft: return .left
        case .mouseMoveRight: return .right
        default: return nil
        }
    }

    var mousePointerClickButton: MousePointerClickButton? {
        switch self {
        case .mouseLeftClick: return .left
        case .mouseRightClick: return .right
        case .mouseMiddleClick: return .middle
        default: return nil
        }
    }
}

enum MousePointerMovement {
    /// One synthetic mouse-move event every ~16 ms (about 60 Hz).
    static let tickMilliseconds: UInt64 = 16
    static let initialStepPoints: CGFloat = 2
    static let maximumStepPoints: CGFloat = 10
    /// Add one point of movement per tick after every eight ticks (~128 ms).
    static let ticksPerAccelerationStep: UInt64 = 8

    /// Slow start, then gradually speed up while the button stays held.
    static func stepPoints(atTick tick: UInt64) -> CGFloat {
        let increases = min(Int(maximumStepPoints - initialStepPoints), Int(tick / ticksPerAccelerationStep))
        return min(maximumStepPoints, initialStepPoints + CGFloat(increases))
    }

    static func delta(direction: MousePointerDirection, stepPoints: CGFloat) -> CGPoint {
        switch direction {
        case .up: return CGPoint(x: 0, y: -stepPoints)
        case .down: return CGPoint(x: 0, y: stepPoints)
        case .left: return CGPoint(x: -stepPoints, y: 0)
        case .right: return CGPoint(x: stepPoints, y: 0)
        }
    }

    /// Combines simultaneously-held directions into one normalized vector.
    /// Opposite keys cancel; three keys collapse to their remaining direction.
    static func unitVector(for directions: [MousePointerDirection]) -> CGPoint {
        var dx: CGFloat = 0
        var dy: CGFloat = 0
        for direction in directions {
            switch direction {
            case .up: dy -= 1
            case .down: dy += 1
            case .left: dx -= 1
            case .right: dx += 1
            }
        }
        let length = hypot(dx, dy)
        guard length > 0 else { return .zero }
        return CGPoint(x: dx / length, y: dy / length)
    }
}

enum MousePointerInjector {
    /// Posts a relative cursor move. CGEvent locations use the global, top-left-origin
    /// display coordinate space. A candidate outside every active display is dropped so
    /// the cursor does not get stuck past an edge.
    static func postMove(
        direction: MousePointerDirection,
        stepPoints: CGFloat,
        currentLocation: () -> CGPoint? = { CGEvent(source: nil)?.location },
        displayBounds: () -> [CGRect] = { MousePointerInjector.activeDisplayBounds() },
        eventPoster: (CGEvent) -> Void = { $0.post(tap: .cghidEventTap) }
    ) -> Bool {
        postMove(
            delta: MousePointerMovement.delta(direction: direction, stepPoints: stepPoints),
            currentLocation: currentLocation,
            displayBounds: displayBounds,
            eventPoster: eventPoster
        )
    }

    static func postMove(
        delta: CGPoint,
        currentLocation: () -> CGPoint? = { CGEvent(source: nil)?.location },
        displayBounds: () -> [CGRect] = { MousePointerInjector.activeDisplayBounds() },
        eventPoster: (CGEvent) -> Void = { $0.post(tap: .cghidEventTap) }
    ) -> Bool {
        guard let origin = currentLocation() else { return false }
        let target = CGPoint(x: origin.x + delta.x, y: origin.y + delta.y)
        let bounds = displayBounds()
        if !bounds.isEmpty, !bounds.contains(where: { $0.contains(target) }) {
            // At a screen edge, moving further out is a handled no-op. Treating it
            // as a failed action would suppress continuous movement and show an
            // error toast while the button is merely pointed at the screen edge.
            return true
        }
        guard let source = CGEventSource(stateID: .hidSystemState),
              let event = CGEvent(
                  mouseEventSource: source,
                  mouseType: .mouseMoved,
                  mouseCursorPosition: target,
                  mouseButton: .left
              )
        else { return false }
        event.flags = []
        event.setIntegerValueField(.mouseEventDeltaX, value: Int64(delta.x.rounded()))
        event.setIntegerValueField(.mouseEventDeltaY, value: Int64(delta.y.rounded()))
        event.setIntegerValueField(.eventSourceUserData, value: KeyboardInjector.syntheticEventMarker)
        eventPoster(event)
        return true
    }

    /// Posts one click at the pointer's current location. The pointer does not move.
    static func click(
        button: MousePointerClickButton,
        currentLocation: () -> CGPoint? = { CGEvent(source: nil)?.location },
        eventPoster: (CGEvent) -> Void = { $0.post(tap: .cghidEventTap) }
    ) -> Bool {
        guard let point = currentLocation(),
              let source = CGEventSource(stateID: .hidSystemState)
        else { return false }
        let types: (down: CGEventType, up: CGEventType)
        let mouseButton: CGMouseButton
        switch button {
        case .left:
            types = (.leftMouseDown, .leftMouseUp)
            mouseButton = .left
        case .right:
            types = (.rightMouseDown, .rightMouseUp)
            mouseButton = .right
        case .middle:
            types = (.otherMouseDown, .otherMouseUp)
            mouseButton = .center
        }
        guard let down = CGEvent(
                  mouseEventSource: source,
                  mouseType: types.down,
                  mouseCursorPosition: point,
                  mouseButton: mouseButton
              ),
              let up = CGEvent(
                  mouseEventSource: source,
                  mouseType: types.up,
                  mouseCursorPosition: point,
                  mouseButton: mouseButton
              )
        else { return false }
        for event in [down, up] {
            event.flags = []
            event.setIntegerValueField(.mouseEventClickState, value: 1)
            event.setIntegerValueField(.eventSourceUserData, value: KeyboardInjector.syntheticEventMarker)
            eventPoster(event)
        }
        return true
    }

    static func activeDisplayBounds() -> [CGRect] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &displays, &count) == .success else { return [] }
        return displays.prefix(Int(count)).map { CGDisplayBounds($0) }
    }
}
