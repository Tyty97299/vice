import Foundation
import simd

/// Streams deterministic city chunks around a focus point. Each update loads
/// and unloads a small, bounded number of chunks so frame spikes stay low and
/// memory only holds the nearby district.
final class CityStreamer {
    let radius: Int
    let defaultLoadBudget: Int
    let defaultUnloadBudget: Int

    private(set) var loaded: [CityChunkCoord: CityChunkSpec] = [:]
    private(set) var totalLoads: Int = 0
    private(set) var totalUnloads: Int = 0

    var totalChunkCount: Int {
        CityPlan.totalChunkCount
    }

    var loadedCount: Int {
        loaded.count
    }

    /// Estimated CPU bytes held by loaded chunk instance and collider data.
    var streamedBytes: Int {
        var bytes = 0
        for spec in loaded.values {
            bytes += spec.estimatedBytes
        }
        return bytes
    }

    init(radius: Int = 2, loadBudget: Int = 2, unloadBudget: Int = 2) {
        self.radius = min(max(radius, 0), CityPlan.chunkCount)
        self.defaultLoadBudget = max(loadBudget, 0)
        self.defaultUnloadBudget = max(unloadBudget, 0)
    }

    /// Advances streaming around `focus`. Returns how many chunks loaded and
    /// unloaded in this call. Non-finite focus values fall back to the city
    /// start so a bad input can never corrupt the loaded set.
    @discardableResult
    func update(
        focus: SIMD2<Float>,
        loadBudget: Int? = nil,
        unloadBudget: Int? = nil
    ) -> (loaded: Int, unloaded: Int) {
        let fx = focus.x.isFinite ? focus.x : CityPlan.playerStart.x
        let fz = focus.y.isFinite ? focus.y : CityPlan.playerStart.y
        let center = CityPlan.chunkCoord(for: SIMD2<Float>(fx, fz))
        let loadLimit = max(loadBudget ?? defaultLoadBudget, 0)
        let unloadLimit = max(unloadBudget ?? defaultUnloadBudget, 0)

        var unloaded = 0
        if unloadLimit > 0 && !loaded.isEmpty {
            let outside = loaded.keys.filter { coord in
                max(abs(coord.col - center.col), abs(coord.row - center.row)) > radius
            }.sorted { lhs, rhs in
                let ld = abs(lhs.col - center.col) + abs(lhs.row - center.row)
                let rd = abs(rhs.col - center.col) + abs(rhs.row - center.row)
                if ld != rd { return ld > rd }
                if lhs.row != rhs.row { return lhs.row < rhs.row }
                return lhs.col < rhs.col
            }
            for coord in outside.prefix(unloadLimit) {
                if loaded.removeValue(forKey: coord) != nil {
                    unloaded += 1
                    totalUnloads += 1
                }
            }
        }

        var loadedNow = 0
        if loadLimit > 0 {
            var candidates: [(coord: CityChunkCoord, distance: Int)] = []
            let rowMin = max(0, center.row - radius)
            let rowMax = min(CityPlan.chunkCount - 1, center.row + radius)
            let colMin = max(0, center.col - radius)
            let colMax = min(CityPlan.chunkCount - 1, center.col + radius)
            if rowMin <= rowMax && colMin <= colMax {
                for row in rowMin...rowMax {
                    for col in colMin...colMax {
                        let coord = CityChunkCoord(col: col, row: row)
                        if loaded[coord] != nil { continue }
                        let distance = abs(col - center.col) + abs(row - center.row)
                        candidates.append((coord, distance))
                    }
                }
            }
            candidates.sort { lhs, rhs in
                if lhs.distance != rhs.distance { return lhs.distance < rhs.distance }
                if lhs.coord.row != rhs.coord.row { return lhs.coord.row < rhs.coord.row }
                return lhs.coord.col < rhs.coord.col
            }
            for candidate in candidates.prefix(loadLimit) {
                guard let spec = CityPlan.chunk(col: candidate.coord.col, row: candidate.coord.row) else {
                    continue
                }
                loaded[candidate.coord] = spec
                loadedNow += 1
                totalLoads += 1
            }
        }

        return (loadedNow, unloaded)
    }

    /// Instance specs for every loaded chunk. Empty when nothing is loaded.
    func instances() -> [CityInstanceSpec] {
        guard !loaded.isEmpty else { return [] }
        var result: [CityInstanceSpec] = []
        let coords = loaded.keys.sorted { lhs, rhs in
            if lhs.row != rhs.row { return lhs.row < rhs.row }
            return lhs.col < rhs.col
        }
        for coord in coords {
            if let spec = loaded[coord] {
                result.append(contentsOf: spec.instances)
            }
        }
        return result
    }

    /// Collision boxes of loaded chunks (empty when nothing is loaded).
    func loadedColliders() -> [CityCollisionBox] {
        var result: [CityCollisionBox] = []
        for spec in loaded.values {
            result.append(contentsOf: spec.colliders)
            result.append(contentsOf: spec.propColliders)
        }
        return result
    }

    /// M22: stable, allocation-free chunk walk in grid order. The renderer
    /// uses this instead of building and sorting an instance array per frame.
    func forEachLoadedChunk(_ body: (CityChunkSpec) -> Void) {
        guard !loaded.isEmpty else { return }
        for row in 0..<CityPlan.chunkCount {
            for col in 0..<CityPlan.chunkCount {
                if let spec = loaded[CityChunkCoord(col: col, row: row)] {
                    body(spec)
                }
            }
        }
    }

    func clear() {
        totalUnloads += loaded.count
        loaded.removeAll()
    }
}
