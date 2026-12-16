import Foundation
import simd

// M7 pedestrian cash drops: when the driven car hits a pedestrian a small cash
// wad falls to the pavement. The player walks over it to collect it. Amounts
// are deterministic from a seed so tests are repeatable.

struct CashPickup: Equatable {
    let id: Int
    let position: SIMD2<Float>
    let amount: Int
    var age: Float
}

struct CashPickupWorld {
    static let maxPickups = 16
    static let lifetime: Float = 75.0
    static let pickupRadius: Float = 1.45
    static let denominations: [Int] = [5, 10, 20, 25, 50]

    private(set) var pickups: [CashPickup] = []
    private(set) var totalDropped: Int = 0
    private(set) var totalCollected: Int = 0
    private var nextID: Int = 1

    static func dropAmount(seed: Int) -> Int {
        let mixed = UInt64(truncatingIfNeeded: seed) &* 6364136223846793005 &+ 1442695040888963407
        let index = Int((mixed >> 33) % UInt64(denominations.count))
        return denominations[index]
    }

    @discardableResult
    mutating func drop(from position: SIMD2<Float>, seed: Int) -> CashPickup? {
        guard position.x.isFinite, position.y.isFinite else { return nil }
        if pickups.count >= CashPickupWorld.maxPickups {
            pickups.removeFirst()
        }
        let amount = CashPickupWorld.dropAmount(seed: seed)
        let pickup = CashPickup(id: nextID, position: position, amount: amount, age: 0.0)
        nextID += 1
        totalDropped += amount
        pickups.append(pickup)
        return pickup
    }

    mutating func update(deltaTime: Float) {
        let dt = deltaTime.isFinite ? max(deltaTime, 0.0) : 0.0
        guard dt > 0.0, !pickups.isEmpty else { return }
        for index in pickups.indices {
            pickups[index].age += dt
        }
        pickups.removeAll { $0.age >= CashPickupWorld.lifetime }
    }

    /// Collects every wad within reach. Returns nothing while the player is in
    /// a car, so cash is picked up on foot with the bend animation.
    mutating func collectNear(playerPosition: SIMD2<Float>, inCar: Bool) -> [CashPickup] {
        guard !inCar, playerPosition.x.isFinite, playerPosition.y.isFinite, !pickups.isEmpty else {
            return []
        }
        var collected: [CashPickup] = []
        var remaining: [CashPickup] = []
        let r = CashPickupWorld.pickupRadius
        for pickup in pickups {
            let dx = pickup.position.x - playerPosition.x
            let dz = pickup.position.y - playerPosition.y
            if dx * dx + dz * dz <= r * r {
                collected.append(pickup)
            } else {
                remaining.append(pickup)
            }
        }
        if !collected.isEmpty {
            pickups = remaining
            totalCollected += collected.reduce(0) { $0 + $1.amount }
        }
        return collected
    }

    var totalValue: Int {
        pickups.reduce(0) { $0 + $1.amount }
    }

    mutating func clear() {
        pickups.removeAll()
    }

    mutating func reset() {
        pickups.removeAll()
        nextID = 1
        totalDropped = 0
        totalCollected = 0
    }
}
