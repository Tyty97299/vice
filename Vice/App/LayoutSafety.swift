import os
import UIKit

// M13.1 layout safety: a constraint can only be activated when both items
// share a view hierarchy. A bad constraint is logged and skipped so one view
// can never crash the app on launch.

private let viceLayoutLogger = Logger(subsystem: "com.tyty97299.vice", category: "Layout")

private func viceViewsShareHierarchy(_ a: UIView, _ b: UIView) -> Bool {
    if a === b { return true }
    var cursor: UIView? = a
    while let current = cursor {
        if current === b { return true }
        cursor = current.superview
    }
    cursor = b
    while let current = cursor {
        if current === a { return true }
        cursor = current.superview
    }
    return false
}

func viceActivateConstraints(_ constraints: [NSLayoutConstraint], context: String = #fileID) {
    guard !constraints.isEmpty else { return }
    var safe: [NSLayoutConstraint] = []
    safe.reserveCapacity(constraints.count)
    for constraint in constraints {
        let firstView = constraint.firstItem as? UIView
        let secondView = constraint.secondItem as? UIView
        let firstGuide = constraint.firstItem as? UILayoutGuide
        let secondGuide = constraint.secondItem as? UILayoutGuide
        let anchorA = firstView ?? firstGuide?.owningView
        let anchorB = secondView ?? secondGuide?.owningView ?? anchorA
        guard let viewA = anchorA, let viewB = anchorB, viceViewsShareHierarchy(viewA, viewB) else {
            viceLayoutLogger.error(
                "Skipped layout constraint in \(context, privacy: .public): items have no common ancestor"
            )
            continue
        }
        safe.append(constraint)
    }
    if !safe.isEmpty {
        NSLayoutConstraint.activate(safe)
    }
}
