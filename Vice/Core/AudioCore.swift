import Foundation
import simd

// M8 sound core: pure Swift, testable in the Linux-free macOS self-test target.
// No AVFoundation types live here. GameAudioEngine owns the audio graph.

enum GroundSurface: Int, CaseIterable, Equatable {
    case asphalt = 0
    case pavement = 1
    case boardwalk = 2
    case sand = 3

    var title: String {
        switch self {
        case .asphalt: return "ASPHALT"
        case .pavement: return "PAVEMENT"
        case .boardwalk: return "BOARDWALK"
        case .sand: return "SAND"
        }
    }
}

struct AudioSettings: Codable, Equatable {
    var master: Float = 0.80
    var music: Float = 0.72
    var sfx: Float = 0.86
    var muted: Bool = false
    var hapticsEnabled: Bool = true
    var stationIndex: Int = 0

    static let defaultMaster: Float = 0.80
    static let defaultMusic: Float = 0.72
    static let defaultSFX: Float = 0.86
    static let valueRange: ClosedRange<Float> = 0.0...1.0

    func clamped() -> AudioSettings {
        var copy = self
        copy.master = AudioMath.clamp01(master, fallback: AudioSettings.defaultMaster)
        copy.music = AudioMath.clamp01(music, fallback: AudioSettings.defaultMusic)
        copy.sfx = AudioMath.clamp01(sfx, fallback: AudioSettings.defaultSFX)
        copy.stationIndex = RadioCatalog.sanitizedStationIndex(stationIndex)
        return copy
    }

    var masterPercent: Int { Int((master.clamped01 * 100.0).rounded()) }
    var musicPercent: Int { Int((music.clamped01 * 100.0).rounded()) }
    var sfxPercent: Int { Int((sfx.clamped01 * 100.0).rounded()) }
}

private extension Float {
    var clamped01: Float { AudioMath.clamp01(self) }
}

final class AudioSettingsStore {
    static let storageKey = "vice.m8.audio.v1"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> AudioSettings {
        guard let data = defaults.data(forKey: AudioSettingsStore.storageKey),
              let decoded = try? JSONDecoder().decode(AudioSettings.self, from: data) else {
            return AudioSettings()
        }
        return decoded.clamped()
    }

    func save(_ settings: AudioSettings) {
        let clean = settings.clamped()
        if let data = try? JSONEncoder().encode(clean) {
            defaults.set(data, forKey: AudioSettingsStore.storageKey)
        }
    }

    func clear() {
        defaults.removeObject(forKey: AudioSettingsStore.storageKey)
    }
}

enum RadioStationStyle: Int, CaseIterable, Equatable {
    case synthwave = 0
    case hipHop = 1
    case latinChill = 2

    var title: String {
        switch self {
        case .synthwave: return "SYNTHWAVE"
        case .hipHop: return "HIP-HOP"
        case .latinChill: return "CHILL LATIN"
        }
    }

    var bpm: Float {
        switch self {
        case .synthwave: return 112.0
        case .hipHop: return 88.0
        case .latinChill: return 100.0
        }
    }
}

struct RadioStationDefinition: Equatable {
    let index: Int
    let name: String
    let tagline: String
    let style: RadioStationStyle
    let bpm: Int

    var styleTitle: String { style.title }
}

enum RadioCatalog {
    // Original Marisol stations. All music is generated in AudioSynth.
    static let stations: [RadioStationDefinition] = [
        RadioStationDefinition(
            index: 0,
            name: "Neon Coast Radio",
            tagline: "Night-drive synthwave for the coast road",
            style: .synthwave,
            bpm: 112
        ),
        RadioStationDefinition(
            index: 1,
            name: "Marisol Beats",
            tagline: "Lowrider boom-bap and warm keys",
            style: .hipHop,
            bpm: 88
        ),
        RadioStationDefinition(
            index: 2,
            name: "Palms FM",
            tagline: "Chill latin guitar at golden hour",
            style: .latinChill,
            bpm: 100
        )
    ]

    static var count: Int { stations.count }

    static func sanitizedStationIndex(_ index: Int) -> Int {
        guard count > 0 else { return 0 }
        let wrapped = index % count
        return wrapped < 0 ? wrapped + count : wrapped
    }

    static func station(at index: Int) -> RadioStationDefinition {
        stations[sanitizedStationIndex(index)]
    }
}

struct RadioController: Equatable {
    private(set) var stationIndex: Int = 0
    private(set) var isOn: Bool = false

    var station: RadioStationDefinition { RadioCatalog.station(at: stationIndex) }

    mutating func setStationIndex(_ index: Int) {
        stationIndex = RadioCatalog.sanitizedStationIndex(index)
    }

    @discardableResult
    mutating func selectStation(_ index: Int) -> Bool {
        let clean = RadioCatalog.sanitizedStationIndex(index)
        let changed = clean != stationIndex
        stationIndex = clean
        return changed
    }

    @discardableResult
    mutating func nextStation() -> RadioStationDefinition {
        stationIndex = RadioCatalog.sanitizedStationIndex(stationIndex + 1)
        return station
    }

    @discardableResult
    mutating func previousStation() -> RadioStationDefinition {
        stationIndex = RadioCatalog.sanitizedStationIndex(stationIndex - 1)
        return station
    }

    mutating func setInCar(_ inCar: Bool) {
        isOn = inCar
    }
}

struct RadioMix: Equatable {
    let isPlaying: Bool
    let stationIndex: Int
    let gain: Float
    let duck: Float
}

struct AudioFrameSnapshot: Equatable {
    var inCar: Bool = false
    var speedMps: Float = 0.0
    var speedKmh: Float = 0.0
    var throttle: Float = 0.0
    var steering: Float = 0.0
    var braking: Bool = false
    var handbrake: Bool = false
    var horn: Bool = false
    var grounded: Bool = true
    var isSprinting: Bool = false
    var x: Float = 0.0
    var z: Float = 0.0
    var footSurface: GroundSurface = .boardwalk
    var nearbyTrafficCount: Int = 0
    var nearbyPedestrianCount: Int = 0
    var wantedStars: Int = 0
    var policeUnitCount: Int = 0
    var nearestPoliceDistance: Float = 999.0
    var helicopterActive: Bool = false
    var helicopterDistance: Float = 999.0
    var helicopterRadialVelocity: Float = 0.0
    var helicopterOverhead: Float = 0.0
    var missionBriefActive: Bool = false
    var phoneCallActive: Bool = false
    // M11 engine class and stall/misfire state.
    var engineClass: EngineClass = .fourCylinder
    var engineRunning: Bool = true
    var misfire: Float = 0.0
    // M12 interior ambience: profile index and fade level (0 outside).
    var interiorAmbienceRaw: Int = -1
    var interiorLevel: Float = 0.0
}

enum AudioCue: Equatable {
    case jump
    case land(intensity: Float)
    case carDoorOpen
    case carDoorClose
    case crash(intensity: Float)
    case pedImpact(intensity: Float)
    case spikeHit
    case handbrake
    case cashPickup
    case shopPurchase
    case registerRob
    case missionStart
    case missionComplete
    case missionFail
    case wantedStar
    case phoneOpen
    case phoneClose
    case uiClick
    case trafficHonk
    // M13 combat one-shots.
    case gunshotPistol
    case gunshotShotgun
    case gunshotTail
    case impactMetal
    case impactGlass
    case punchHit
    case bodyHit
    case policeShot
    case policeRadio
    case policePhoneCall
}

enum HapticStrength: Equatable {
    case none
    case light(Float)

    var isActive: Bool {
        if case .none = self { return false }
        return true
    }

    var intensity: Float {
        switch self {
        case .none: return 0.0
        case .light(let value): return AudioMath.clamp01(value)
        }
    }
}

enum AudioLoop: Int, CaseIterable, Equatable {
    case engine = 0
    case tyreSqueal
    case brakeHiss
    case wind
    case surf
    case cityBed
    case trafficNear
    case crowdNear
    case sirenNear
    case sirenFar
    case helicopter
    case horn
    case radio
    case engineV8
    case engineMotorcycle

    var bufferKind: AudioBufferKind {
        switch self {
        case .engine: return .engineLoop
        case .tyreSqueal: return .tyreSquealLoop
        case .brakeHiss: return .brakeHissLoop
        case .wind: return .windLoop
        case .surf: return .surfLoop
        case .cityBed: return .cityBedLoop
        case .trafficNear: return .trafficNearLoop
        case .crowdNear: return .crowdNearLoop
        case .sirenNear, .sirenFar: return .sirenLoop
        case .helicopter: return .helicopterLoop
        case .horn: return .hornLoop
        case .radio: return .radioNeonCoast
        case .engineV8: return .engineV8Loop
        case .engineMotorcycle: return .engineMotorcycleLoop
        }
    }

    var usesVarispeed: Bool {
        switch self {
        case .engine, .engineV8, .engineMotorcycle, .sirenNear, .sirenFar, .helicopter: return true
        default: return false
        }
    }

    var usesMusicMixer: Bool { self == .radio }
}

enum AudioBufferKind: Int, CaseIterable, Equatable {
    // Loops
    case engineLoop = 0
    case tyreSquealLoop
    case brakeHissLoop
    case windLoop
    case surfLoop
    case cityBedLoop
    case trafficNearLoop
    case crowdNearLoop
    case sirenLoop
    case helicopterLoop
    case hornLoop
    case engineV8Loop
    case engineMotorcycleLoop
    // One-shot gameplay effects
    case jump
    case land
    case doorOpen
    case doorClose
    case crashLight
    case crashHeavy
    case pedImpact
    case spikeHit
    case handbrake
    case cashPickup
    case shopPurchase
    case registerRob
    case missionStart
    case missionComplete
    case missionFail
    case wantedStar
    case phoneOpen
    case phoneClose
    case uiClick
    case trafficHonk
    case gunshotPistol
    case gunshotShotgun
    case gunshotTail
    case impactMetal
    case impactGlass
    case punchHit
    case bodyHit
    case policeShot
    case policeRadio
    case policePhoneCall
    // Footsteps: 3 variants per surface, in GroundSurface raw order.
    case footstepAsphalt0
    case footstepAsphalt1
    case footstepAsphalt2
    case footstepPavement0
    case footstepPavement1
    case footstepPavement2
    case footstepBoardwalk0
    case footstepBoardwalk1
    case footstepBoardwalk2
    case footstepSand0
    case footstepSand1
    case footstepSand2
    // Original radio music loops
    case radioNeonCoast
    case radioMarisolBeats
    case radioPalmsFM

    static let loopKinds: [AudioBufferKind] = [
        .engineLoop, .tyreSquealLoop, .brakeHissLoop, .windLoop, .surfLoop,
        .cityBedLoop, .trafficNearLoop, .crowdNearLoop, .sirenLoop,
        .helicopterLoop, .hornLoop, .engineV8Loop, .engineMotorcycleLoop
    ]

    static let oneShotKinds: [AudioBufferKind] = [
        .jump, .land, .doorOpen, .doorClose, .crashLight, .crashHeavy,
        .pedImpact, .spikeHit, .handbrake, .cashPickup, .shopPurchase,
        .registerRob, .missionStart, .missionComplete, .missionFail,
        .wantedStar, .phoneOpen, .phoneClose, .uiClick, .trafficHonk,
        .gunshotPistol, .gunshotShotgun, .gunshotTail, .impactMetal,
        .impactGlass, .punchHit, .bodyHit, .policeShot, .policeRadio,
        .policePhoneCall
    ]

    static let footstepKinds: [AudioBufferKind] = [
        .footstepAsphalt0, .footstepAsphalt1, .footstepAsphalt2,
        .footstepPavement0, .footstepPavement1, .footstepPavement2,
        .footstepBoardwalk0, .footstepBoardwalk1, .footstepBoardwalk2,
        .footstepSand0, .footstepSand1, .footstepSand2
    ]

    static let musicKinds: [AudioBufferKind] = [
        .radioNeonCoast, .radioMarisolBeats, .radioPalmsFM
    ]

    static func footstep(_ surface: GroundSurface, variant: Int) -> AudioBufferKind {
        let v = min(max(variant, 0), 2)
        let base: AudioBufferKind
        switch surface {
        case .asphalt: base = .footstepAsphalt0
        case .pavement: base = .footstepPavement0
        case .boardwalk: base = .footstepBoardwalk0
        case .sand: base = .footstepSand0
        }
        return AudioBufferKind(rawValue: base.rawValue + v) ?? base
    }

    static func music(for style: RadioStationStyle) -> AudioBufferKind {
        switch style {
        case .synthwave: return .radioNeonCoast
        case .hipHop: return .radioMarisolBeats
        case .latinChill: return .radioPalmsFM
        }
    }

    static func music(forStation index: Int) -> AudioBufferKind {
        music(for: RadioCatalog.station(at: index).style)
    }

    var isLoop: Bool { rawValue <= AudioBufferKind.hornLoop.rawValue }
    var isMusic: Bool { rawValue >= AudioBufferKind.radioNeonCoast.rawValue }

    var duration: Float {
        switch self {
        case .engineLoop: return 2.0
        case .tyreSquealLoop: return 1.0
        case .brakeHissLoop: return 0.8
        case .windLoop: return 3.0
        case .surfLoop: return 6.0
        case .cityBedLoop: return 6.0
        case .trafficNearLoop: return 4.0
        case .crowdNearLoop: return 4.0
        case .sirenLoop: return 1.6
        case .helicopterLoop: return 1.2
        case .hornLoop: return 0.6
        case .engineV8Loop: return 2.0
        case .engineMotorcycleLoop: return 1.6
        case .jump: return 0.20
        case .land: return 0.24
        case .doorOpen: return 0.26
        case .doorClose: return 0.22
        case .crashLight: return 0.40
        case .crashHeavy: return 0.75
        case .pedImpact: return 0.18
        case .spikeHit: return 0.40
        case .handbrake: return 0.30
        case .cashPickup: return 0.30
        case .shopPurchase: return 0.38
        case .registerRob: return 0.42
        case .missionStart: return 0.45
        case .missionComplete: return 0.60
        case .missionFail: return 0.55
        case .wantedStar: return 0.28
        case .phoneOpen: return 0.16
        case .phoneClose: return 0.16
        case .uiClick: return 0.06
        case .trafficHonk: return 0.55
        case .gunshotPistol: return 0.26
        case .gunshotShotgun: return 0.55
        case .gunshotTail: return 0.90
        case .impactMetal: return 0.22
        case .impactGlass: return 0.35
        case .punchHit: return 0.16
        case .bodyHit: return 0.24
        case .policeShot: return 0.26
        case .policeRadio: return 0.45
        case .policePhoneCall: return 0.60
        case .footstepAsphalt0, .footstepAsphalt1, .footstepAsphalt2,
             .footstepPavement0, .footstepPavement1, .footstepPavement2,
             .footstepBoardwalk0, .footstepBoardwalk1, .footstepBoardwalk2:
            return 0.18
        case .footstepSand0, .footstepSand1, .footstepSand2:
            return 0.20
        case .radioNeonCoast:
            return Float(AudioSynth.musicFrameCount(style: .synthwave)) / AudioSynth.sampleRate
        case .radioMarisolBeats:
            return Float(AudioSynth.musicFrameCount(style: .hipHop)) / AudioSynth.sampleRate
        case .radioPalmsFM:
            return Float(AudioSynth.musicFrameCount(style: .latinChill)) / AudioSynth.sampleRate
        }
    }
}

enum SoundEffect: Equatable {
    case jump
    case land
    case doorOpen
    case doorClose
    case crashLight
    case crashHeavy
    case pedImpact
    case spikeHit
    case handbrake
    case cashPickup
    case shopPurchase
    case registerRob
    case missionStart
    case missionComplete
    case missionFail
    case wantedStar
    case phoneOpen
    case phoneClose
    case uiClick
    case trafficHonk
    case gunshotPistol
    case gunshotShotgun
    case gunshotTail
    case impactMetal
    case impactGlass
    case punchHit
    case bodyHit
    case policeShot
    case policeRadio
    case policePhoneCall
    case footstep(surface: GroundSurface, variant: Int)

    var bufferKind: AudioBufferKind {
        switch self {
        case .jump: return .jump
        case .land: return .land
        case .doorOpen: return .doorOpen
        case .doorClose: return .doorClose
        case .crashLight: return .crashLight
        case .crashHeavy: return .crashHeavy
        case .pedImpact: return .pedImpact
        case .spikeHit: return .spikeHit
        case .handbrake: return .handbrake
        case .cashPickup: return .cashPickup
        case .shopPurchase: return .shopPurchase
        case .registerRob: return .registerRob
        case .missionStart: return .missionStart
        case .missionComplete: return .missionComplete
        case .missionFail: return .missionFail
        case .wantedStar: return .wantedStar
        case .phoneOpen: return .phoneOpen
        case .phoneClose: return .phoneClose
        case .uiClick: return .uiClick
        case .trafficHonk: return .trafficHonk
        case .gunshotPistol: return .gunshotPistol
        case .gunshotShotgun: return .gunshotShotgun
        case .gunshotTail: return .gunshotTail
        case .impactMetal: return .impactMetal
        case .impactGlass: return .impactGlass
        case .punchHit: return .punchHit
        case .bodyHit: return .bodyHit
        case .policeShot: return .policeShot
        case .policeRadio: return .policeRadio
        case .policePhoneCall: return .policePhoneCall
        case .footstep(let surface, let variant):
            return AudioBufferKind.footstep(surface, variant: variant)
        }
    }

    var duration: Float { bufferKind.duration }

    var gain: Float {
        switch self {
        case .jump: return 0.30
        case .land: return 0.42
        case .doorOpen: return 0.42
        case .doorClose: return 0.46
        case .crashLight: return 0.60
        case .crashHeavy: return 0.80
        case .pedImpact: return 0.50
        case .spikeHit: return 0.55
        case .handbrake: return 0.46
        case .cashPickup: return 0.46
        case .shopPurchase: return 0.48
        case .registerRob: return 0.50
        case .missionStart: return 0.50
        case .missionComplete: return 0.54
        case .missionFail: return 0.48
        case .wantedStar: return 0.46
        case .phoneOpen: return 0.34
        case .phoneClose: return 0.32
        case .uiClick: return 0.26
        case .trafficHonk: return 0.56
        case .gunshotPistol: return 0.80
        case .gunshotShotgun: return 0.90
        case .gunshotTail: return 0.42
        case .impactMetal: return 0.52
        case .impactGlass: return 0.50
        case .punchHit: return 0.44
        case .bodyHit: return 0.48
        case .policeShot: return 0.78
        case .policeRadio: return 0.48
        case .policePhoneCall: return 0.50
        case .footstep: return 0.34
        }
    }

    var priority: Int {
        switch self {
        case .crashHeavy, .gunshotShotgun, .gunshotPistol, .policeShot: return 5
        case .crashLight, .pedImpact, .spikeHit, .punchHit, .bodyHit, .impactMetal, .impactGlass: return 4
        case .missionStart, .missionComplete, .missionFail, .wantedStar, .policePhoneCall, .policeRadio: return 3
        case .cashPickup, .shopPurchase, .registerRob, .handbrake, .land: return 2
        case .footstep: return 1
        default: return 2
        }
    }
}

extension AudioCue {
    /// One-shot buffer and gain scale. Nil cues are handled elsewhere (horn loop, handbrake loop edge).
    func oneShot() -> (SoundEffect, Float)? {
        switch self {
        case .jump: return (.jump, 1.0)
        case .land(let intensity): return (.land, 0.55 + 0.45 * AudioMath.clamp01(intensity))
        case .carDoorOpen: return (.doorOpen, 1.0)
        case .carDoorClose: return (.doorClose, 1.0)
        case .crash(let intensity):
            let i = AudioMath.clamp01(intensity)
            return (i > 0.55 ? .crashHeavy : .crashLight, 0.55 + 0.45 * i)
        case .pedImpact(let intensity):
            return (.pedImpact, 0.55 + 0.45 * AudioMath.clamp01(intensity))
        case .spikeHit: return (.spikeHit, 1.0)
        case .handbrake: return (.handbrake, 1.0)
        case .cashPickup: return (.cashPickup, 1.0)
        case .shopPurchase: return (.shopPurchase, 1.0)
        case .registerRob: return (.registerRob, 1.0)
        case .missionStart: return (.missionStart, 1.0)
        case .missionComplete: return (.missionComplete, 1.0)
        case .missionFail: return (.missionFail, 1.0)
        case .wantedStar: return (.wantedStar, 1.0)
        case .phoneOpen: return (.phoneOpen, 1.0)
        case .phoneClose: return (.phoneClose, 1.0)
        case .uiClick: return (.uiClick, 1.0)
        case .trafficHonk: return (.trafficHonk, 0.9)
        case .gunshotPistol: return (.gunshotPistol, 1.0)
        case .gunshotShotgun: return (.gunshotShotgun, 1.0)
        case .gunshotTail: return (.gunshotTail, 1.0)
        case .impactMetal: return (.impactMetal, 1.0)
        case .impactGlass: return (.impactGlass, 1.0)
        case .punchHit: return (.punchHit, 1.0)
        case .bodyHit: return (.bodyHit, 1.0)
        case .policeShot: return (.policeShot, 1.0)
        case .policeRadio: return (.policeRadio, 1.0)
        case .policePhoneCall: return (.policePhoneCall, 1.0)
        }
    }
}

enum AudioGraphBudget {
    static let oneShotVoices = AudioVoicePool.maxVoices
    static let loopVoices = 15
    static let varispeedUnits = 6
    static let totalPlayerNodes = oneShotVoices + loopVoices
    static let maxBuffers = SynthesizedAudioBank.maxBuffers
    static let loopNodeCount = AudioLoop.allCases.count
    static let varispeedLoopCount = AudioLoop.allCases.filter { $0.usesVarispeed }.count
}

struct AudioVoiceSlot: Equatable {
    var sound: SoundEffect? = nil
    var remaining: Float = 0.0
    var priority: Int = 0
    var serial: UInt64 = 0
}

struct AudioVoicePool: Equatable {
    static let maxVoices = 10
    private(set) var slots: [AudioVoiceSlot]
    private var nextSerial: UInt64 = 0

    init() {
        self.slots = Array(repeating: AudioVoiceSlot(), count: AudioVoicePool.maxVoices)
    }

    var capacity: Int { AudioVoicePool.maxVoices }

    var activeCount: Int {
        slots.filter { $0.sound != nil && $0.remaining > 0.0 }.count
    }

    var activeSounds: [SoundEffect] {
        slots.compactMap { slot in
            guard slot.sound != nil && slot.remaining > 0.0 else { return nil }
            return slot.sound
        }
    }

    var freeCount: Int { AudioVoicePool.maxVoices - activeCount }

    var totalRemaining: Float {
        slots.reduce(Float(0.0)) { $0 + max($1.remaining, 0.0) }
    }

    mutating func update(deltaTime: Float) {
        let dt = deltaTime.isFinite ? max(deltaTime, 0.0) : 0.0
        guard dt > 0.0 else { return }
        for index in slots.indices where slots[index].sound != nil {
            slots[index].remaining -= dt
            if slots[index].remaining <= 0.0 {
                slots[index] = AudioVoiceSlot()
            }
        }
    }

    /// Returns the fixed voice slot to use. Busy pool steals the lowest priority, oldest voice.
    mutating func allocate(_ sound: SoundEffect, duration: Float, priority: Int) -> Int {
        let safeDuration = (duration.isFinite && duration > 0.0) ? duration : 0.1
        if let free = slots.firstIndex(where: { $0.sound == nil || $0.remaining <= 0.0 }) {
            nextSerial &+= 1
            slots[free] = AudioVoiceSlot(sound: sound, remaining: safeDuration, priority: priority, serial: nextSerial)
            return free
        }
        var victim = 0
        for index in 1..<slots.count {
            let candidate = slots[index]
            let current = slots[victim]
            if candidate.priority < current.priority {
                victim = index
            } else if candidate.priority == current.priority {
                if candidate.serial < current.serial {
                    victim = index
                } else if candidate.serial == current.serial && candidate.remaining < current.remaining {
                    victim = index
                }
            }
        }
        nextSerial &+= 1
        slots[victim] = AudioVoiceSlot(sound: sound, remaining: safeDuration, priority: priority, serial: nextSerial)
        return victim
    }

    mutating func stopAll() {
        slots = Array(repeating: AudioVoiceSlot(), count: AudioVoicePool.maxVoices)
    }
}

final class SynthesizedAudioBank {
    static let maxBuffers = 58
    private var cache: [[Float]?]
    private(set) var generationCount: Int = 0

    init() {
        self.cache = Array(repeating: nil, count: AudioBufferKind.allCases.count)
    }

    var capacity: Int { AudioBufferKind.allCases.count }
    var cachedCount: Int { cache.filter { $0 != nil }.count }

    func sample(for kind: AudioBufferKind) -> [Float] {
        let index = kind.rawValue
        guard index >= 0 && index < cache.count else { return [] }
        if let existing = cache[index] { return existing }
        let generated = AudioSynth.make(kind)
        cache[index] = generated
        generationCount += 1
        return generated
    }

    func preloadAll() {
        for kind in AudioBufferKind.allCases {
            _ = sample(for: kind)
        }
    }
}

// MARK: - Audio math

enum AudioMath {
    static let soundSpeed: Float = 343.0
    static let walkThreshold: Float = 0.35
    static let jogThreshold: Float = 1.75
    static let sprintSpeedThreshold: Float = 3.0

    static func clamp01(_ value: Float, fallback: Float = 0.0) -> Float {
        guard value.isFinite else { return fallback }
        return min(max(value, 0.0), 1.0)
    }

    static func clamp(_ value: Float, _ lower: Float, _ upper: Float) -> Float {
        guard value.isFinite else { return lower }
        return min(max(value, lower), upper)
    }

    /// Soft limiter curve. Linear below the knee, tanh above it, never past +/-1.
    static func softLimit(_ value: Float) -> Float {
        guard value.isFinite else { return 0.0 }
        let knee: Float = 0.78
        let magnitude = abs(value)
        if magnitude <= knee { return value }
        let ceiling: Float = 0.22
        let compressed = knee + ceiling * tanhf((magnitude - knee) / ceiling)
        return value < 0.0 ? -compressed : compressed
    }

    static func approach(current: Float, target: Float, deltaTime: Float, rate: Float) -> Float {
        guard current.isFinite else { return target.isFinite ? target : 0.0 }
        guard target.isFinite else { return current }
        let dt = deltaTime.isFinite ? max(deltaTime, 0.0) : 0.0
        guard dt > 0.0, rate.isFinite, rate > 0.0 else { return current }
        let factor = 1.0 - expf(-rate * dt)
        return current + (target - current) * factor
    }

    static func groupGains(master: Float, music: Float, sfx: Float, muted: Bool) -> (master: Float, music: Float, sfx: Float) {
        if muted { return (0.0, 0.0, 0.0) }
        return (
            clamp01(master, fallback: AudioSettings.defaultMaster),
            clamp01(music, fallback: AudioSettings.defaultMusic),
            clamp01(sfx, fallback: AudioSettings.defaultSFX)
        )
    }

    static func surface(x: Float, z: Float) -> GroundSurface {
        let sx = x.isFinite ? x : CityPlan.playerStart.x
        let sz = z.isFinite ? z : CityPlan.playerStart.y
        if sz < CityPlan.promenadeSouthZ { return .sand }
        if sz < CityPlan.promenadeNorthZ { return .boardwalk }
        let rawCol = Int(floorf((sx + CityPlan.halfExtent) / CityPlan.cellSize))
        let rawRow = Int(floorf((sz + CityPlan.halfExtent) / CityPlan.cellSize))
        let col = min(max(rawCol, 0), CityPlan.chunkCount - 1)
        let row = min(max(rawRow, 0), CityPlan.chunkCount - 1)
        if row == 0 { return .asphalt }
        let center = CityPlan.chunkCenter(col: col, row: row)
        let dx = sx - center.x
        let dz = sz - center.y
        if abs(dx) <= CityPlan.sidewalkHalf && abs(dz) <= CityPlan.sidewalkHalf {
            return .pavement
        }
        return .asphalt
    }

    static func gait(speed: Float, sprinting: Bool) -> FootGait {
        let s = speed.isFinite ? max(speed, 0.0) : 0.0
        if sprinting && s >= sprintSpeedThreshold * 0.72 { return .sprint }
        if s >= jogThreshold { return .jog }
        return .walk
    }

    static func footstepCadence(speed: Float, sprinting: Bool) -> Float {
        let s = speed.isFinite ? max(speed, 0.0) : 0.0
        guard s > walkThreshold else { return 0.0 }
        switch gait(speed: s, sprinting: sprinting) {
        case .walk:
            return clamp(1.55 + s * 0.28, 1.5, 2.6)
        case .jog:
            return clamp(2.35 + (s - jogThreshold) * 0.30, 2.2, 3.0)
        case .sprint:
            return clamp(3.05 + (s - sprintSpeedThreshold) * 0.16, 2.9, 3.7)
        }
    }

    static func footstepGain(speed: Float, sprinting: Bool, surface: GroundSurface) -> Float {
        let s = speed.isFinite ? max(speed, 0.0) : 0.0
        guard s > walkThreshold else { return 0.0 }
        let gaitGain: Float
        switch gait(speed: s, sprinting: sprinting) {
        case .walk: gaitGain = 0.55
        case .jog: gaitGain = 0.78
        case .sprint: gaitGain = 1.0
        }
        let surfaceGain: Float
        switch surface {
        case .asphalt: surfaceGain = 0.95
        case .pavement: surfaceGain = 1.05
        case .boardwalk: surfaceGain = 1.0
        case .sand: surfaceGain = 0.70
        }
        return clamp(gaitGain * surfaceGain * (0.72 + 0.28 * clamp01(s / (sprintSpeedThreshold * 1.8))), 0.0, 1.0)
    }

    static func footstepVariant(stepIndex: Int, surface: GroundSurface) -> Int {
        let safeStep = abs(stepIndex)
        let offset = surface.rawValue * 2
        return (safeStep + offset) % 3
    }

    static func engineRate(rpm: Float) -> Float {
        let r = rpm.isFinite ? rpm : VehicleDrivetrain.idleRPM
        return clamp(r / 2400.0, 0.55, 2.30)
    }

    static func engineGain(rpm: Float, throttle: Float, speed: Float) -> Float {
        guard rpm.isFinite else { return 0.0 }
        let load = clamp01(throttle)
        let rpmNorm = clamp01((rpm - 700.0) / (VehicleDrivetrain.redlineRPM - 700.0))
        let speedNorm = clamp01(speed / 180.0)
        return clamp(0.10 + 0.17 * rpmNorm + 0.26 * load * (0.40 + 0.60 * rpmNorm) + 0.05 * speedNorm, 0.0, 0.65)
    }

    static func tireSquealIntensity(speed: Float, steering: Float, throttle: Float, handbrake: Bool) -> Float {
        let s = speed.isFinite ? max(speed, 0.0) : 0.0
        let steer = steering.isFinite ? abs(steering) : 0.0
        guard s > 6.0 else { return 0.0 }
        let slip = steer * s
        var value = clamp01((slip - 2.8) / 4.8)
        if handbrake && s > 5.0 { value = max(value, 0.72) }
        let load = 0.78 + 0.22 * clamp01(throttle)
        return clamp01(value * load)
    }

    static func brakeHissGain(speed: Float, braking: Bool, handbrake: Bool) -> Float {
        let s = speed.isFinite ? max(speed, 0.0) : 0.0
        guard (braking || handbrake) && s > 0.8 else { return 0.0 }
        let base = clamp01(s / 20.0)
        return clamp(base * (handbrake ? 0.72 : 0.58), 0.0, 0.72)
    }

    static func windGain(speedMps: Float, inCar: Bool) -> Float {
        let s = speedMps.isFinite ? abs(speedMps) : 0.0
        if inCar {
            return clamp01((s - 7.0) / 38.0) * 0.52
        }
        return clamp01((s - 2.2) / 6.0) * 0.26
    }

    static func nearbyGain(count: Int, cap: Int) -> Float {
        guard count > 0, cap > 0 else { return 0.0 }
        return clamp01(Float(count) / Float(cap))
    }

    static func beachGain(z: Float) -> Float {
        let safeZ = z.isFinite ? z : CityPlan.promenadeNorthZ
        // 0 north of the promenade, rising to 1 on the open sand.
        let proximity = clamp01((CityPlan.promenadeNorthZ - 4.0 - safeZ) / 52.0)
        return clamp(proximity * 0.82, 0.0, 0.82)
    }

    static func radioDuck(missionBrief: Bool, phoneCall: Bool, wantedStars: Int) -> Float {
        var duck: Float = 1.0
        if wantedStars >= 3 { duck = min(duck, 0.82) }
        if missionBrief { duck = min(duck, 0.42) }
        if phoneCall { duck = min(duck, 0.32) }
        return duck
    }

    static func radioMix(
        inCar: Bool,
        speedKmh: Float,
        missionBrief: Bool,
        phoneCall: Bool,
        wantedStars: Int,
        stationIndex: Int,
        musicVolume: Float
    ) -> RadioMix {
        let station = RadioCatalog.sanitizedStationIndex(stationIndex)
        guard inCar else {
            return RadioMix(isPlaying: false, stationIndex: station, gain: 0.0, duck: 1.0)
        }
        let safeSpeed = speedKmh.isFinite ? max(speedKmh, 0.0) : 0.0
        let duck = radioDuck(missionBrief: missionBrief, phoneCall: phoneCall, wantedStars: wantedStars)
        let roadLift = 0.88 + 0.12 * clamp01(safeSpeed / 150.0)
        let gain = clamp01(musicVolume) * roadLift * duck
        return RadioMix(isPlaying: true, stationIndex: station, gain: gain, duck: duck)
    }

    static func sirenGain(distance: Float, unitCount: Int) -> Float {
        guard unitCount > 0 else { return 0.0 }
        let d = distance.isFinite ? max(distance, 0.0) : 999.0
        guard d < 140.0 else { return 0.0 }
        let near = 1.0 / (1.0 + d / 26.0)
        let countFactor = 0.55 + 0.11 * Float(min(unitCount, 5))
        return clamp(near * countFactor * 0.85, 0.0, 0.88)
    }

    static func sirenBackupGain(distance: Float, unitCount: Int) -> Float {
        guard unitCount >= 2 else { return 0.0 }
        let extra = Float(min(unitCount - 1, 4)) / 4.0
        return clamp(sirenGain(distance: distance * 1.15, unitCount: unitCount) * (0.35 + 0.45 * extra), 0.0, 0.72)
    }

    static func sirenRate(unitCount: Int, distance: Float) -> Float {
        let d = distance.isFinite ? max(distance, 0.0) : 999.0
        let unitLift = min(Float(max(unitCount - 1, 0)), 4.0) * 0.012
        let distanceFactor = (1.0 - clamp01(d / 160.0)) * 0.018
        return clamp(1.0 + unitLift - distanceFactor, 0.92, 1.08)
    }

    static func heliGain(distance: Float, active: Bool) -> Float {
        guard active else { return 0.0 }
        let d = distance.isFinite ? max(distance, 0.0) : 999.0
        guard d < 160.0 else { return 0.0 }
        let near = 1.0 - d / 160.0
        return clamp(powf(near, 1.35) * 0.60, 0.0, 0.62)
    }

    /// Positive radial velocity = closing on the listener (higher pitch). Overhead lowers pitch slightly.
    static func heliDopplerRate(radialVelocity: Float, overhead: Float) -> Float {
        let v = radialVelocity.isFinite ? radialVelocity : 0.0
        let o = clamp01(overhead)
        let doppler = clamp(v / 70.0, -0.16, 0.16)
        return clamp(1.04 + doppler - 0.10 * o, 0.84, 1.20)
    }

    static func haptic(for cue: AudioCue) -> HapticStrength {
        switch cue {
        case .crash(let intensity):
            return .light(0.55 + 0.35 * clamp01(intensity))
        case .pedImpact(let intensity):
            return .light(0.45 + 0.25 * clamp01(intensity))
        case .spikeHit:
            return .light(0.50)
        case .cashPickup:
            return .light(0.55)
        case .wantedStar:
            return .light(0.45)
        case .gunshotShotgun, .policeShot:
            return .light(0.90)
        case .gunshotPistol:
            return .light(0.68)
        case .punchHit, .bodyHit:
            return .light(0.55)
        case .impactMetal, .impactGlass:
            return .light(0.35)
        case .policePhoneCall, .policeRadio:
            return .light(0.40)
        default:
            return .none
        }
    }
}

enum FootGait: Int, CaseIterable, Equatable {
    case walk = 0
    case jog = 1
    case sprint = 2

    var title: String {
        switch self {
        case .walk: return "WALK"
        case .jog: return "JOG"
        case .sprint: return "SPRINT"
        }
    }
}

struct EngineOutput: Equatable {
    let gear: Int
    let rpm: Float
    let load: Float
    let rate: Float
    let volume: Float
}

struct VehicleDrivetrain: Equatable {
    static let gearCount = 5
    static let idleRPM: Float = 850.0
    static let redlineRPM: Float = 6500.0
    /// Up-shift speed in km/h from gear 1->2, 2->3, 3->4, 4->5.
    static let upshiftSpeeds: [Float] = [30.0, 58.0, 92.0, 130.0]
    /// Down-shift speed in km/h from gear 2->1, 3->2, 4->3, 5->4.
    static let downshiftSpeeds: [Float] = [22.0, 46.0, 76.0, 110.0]
    static let topSpeed: Float = 190.0

    private(set) var gear: Int = 1
    private(set) var rpm: Float = VehicleDrivetrain.idleRPM

    mutating func reset() {
        gear = 1
        rpm = VehicleDrivetrain.idleRPM
    }

    mutating func update(deltaTime: Float, speedKmh: Float, throttle: Float, inCar: Bool) -> EngineOutput {
        let dt = deltaTime.isFinite ? min(max(deltaTime, 0.0), 0.1) : 0.0
        let speed = speedKmh.isFinite ? max(speedKmh, 0.0) : 0.0
        let load = AudioMath.clamp01(throttle)
        if !inCar {
            gear = 1
            rpm = AudioMath.approach(current: rpm, target: VehicleDrivetrain.idleRPM, deltaTime: dt, rate: 1.5)
            return EngineOutput(
                gear: 1,
                rpm: rpm,
                load: 0.0,
                rate: AudioMath.engineRate(rpm: rpm),
                volume: 0.0
            )
        }
        var guardCount = 0
        while gear < VehicleDrivetrain.gearCount
                && speed >= VehicleDrivetrain.upshiftSpeeds[gear - 1]
                && guardCount < 8 {
            gear += 1
            guardCount += 1
        }
        while gear > 1
                && speed < VehicleDrivetrain.downshiftSpeeds[gear - 2]
                && guardCount < 8 {
            gear -= 1
            guardCount += 1
        }
        let lower: Float = gear == 1 ? 0.0 : VehicleDrivetrain.upshiftSpeeds[gear - 2]
        let upper: Float = gear < VehicleDrivetrain.gearCount
            ? VehicleDrivetrain.upshiftSpeeds[gear - 1]
            : VehicleDrivetrain.topSpeed
        let span = max(upper - lower, 1.0)
        let fraction = AudioMath.clamp01((speed - lower) / span)
        var target = VehicleDrivetrain.idleRPM
            + fraction * (VehicleDrivetrain.redlineRPM * 0.82 - VehicleDrivetrain.idleRPM)
            + load * 700.0
        if speed < 0.5 {
            target = VehicleDrivetrain.idleRPM + load * 1500.0
        }
        target = min(max(target, VehicleDrivetrain.idleRPM), VehicleDrivetrain.redlineRPM)
        rpm = AudioMath.approach(current: rpm, target: target, deltaTime: dt, rate: 4.5)
        return EngineOutput(
            gear: gear,
            rpm: rpm,
            load: load,
            rate: AudioMath.engineRate(rpm: rpm),
            volume: AudioMath.engineGain(rpm: rpm, throttle: load, speed: speed)
        )
    }
}

// MARK: - Procedural synthesis

enum AudioSynth {
    static let sampleRate: Float = 44100.0
    static let twoPi: Float = 6.283185307179586

    static func frames(_ seconds: Float) -> Int {
        max(Int((seconds * sampleRate).rounded()), 1)
    }

    static func seconds(_ frame: Int) -> Float {
        Float(frame) / sampleRate
    }

    static func midi(_ note: Float) -> Float {
        440.0 * powf(2.0, (note - 69.0) / 12.0)
    }

    static func musicFrameCount(style: RadioStationStyle) -> Int {
        let beats: Float = 16.0
        let beatSeconds = 60.0 / style.bpm
        return Int((beatSeconds * beats * sampleRate).rounded())
    }

    /// Deterministic pseudo-random noise in -1...1.
    static func noise(_ index: Int, _ seed: Int) -> Float {
        var x = UInt32(truncatingIfNeeded: index) &* 747796405 &+ UInt32(truncatingIfNeeded: seed) &* 2891336453
        x ^= x >> 16
        x = x &* 2246822519
        x ^= x >> 13
        x = x &* 3266489917
        x ^= x >> 16
        return Float(x & 0xFFFF) / 32767.5 - 1.0
    }

    static func lowPassedNoise(count: Int, seed: Int, alpha: Float) -> [Float] {
        var out = [Float](repeating: 0.0, count: count)
        var state: Float = 0.0
        for i in 0..<count {
            let n = noise(i, seed)
            state += alpha * (n - state)
            out[i] = state
        }
        return out
    }

    static func normalized(_ samples: [Float], peak: Float) -> [Float] {
        var maxAbs: Float = 0.000001
        for value in samples where value.isFinite {
            maxAbs = max(maxAbs, abs(value))
        }
        let scale = peak / maxAbs
        var out = samples
        for i in out.indices {
            let v = out[i] * scale
            out[i] = v.isFinite ? min(max(v, -1.0), 1.0) : 0.0
        }
        return out
    }

    static func edgeFaded(_ samples: [Float], fade: Int) -> [Float] {
        var out = samples
        let count = out.count
        let f = min(max(fade, 0), count / 2)
        guard f > 0 else { return out }
        for i in 0..<f {
            let gain = Float(i) / Float(f)
            out[i] *= gain
            out[count - 1 - i] *= gain
        }
        return out
    }

    /// Wrap-blends the tail into the head so the loop point is continuous.
    static func seamless(_ raw: [Float], frames: Int, fade: Int) -> [Float] {
        let n = min(max(frames, 1), raw.count)
        let f = min(max(fade, 0), max(raw.count - n, 0))
        var out = [Float](repeating: 0.0, count: n)
        for i in 0..<n {
            if i < f {
                let t = Float(i) / Float(f)
                out[i] = raw[n + i] * (1.0 - t) + raw[i] * t
            } else {
                out[i] = raw[i]
            }
        }
        return out
    }

    static func finish(_ samples: [Float], peak: Float, edgeFade: Int = 96) -> [Float] {
        edgeFaded(normalized(samples, peak: peak), fade: edgeFade)
    }

    static func make(_ kind: AudioBufferKind) -> [Float] {
        switch kind {
        case .engineLoop: return makeEngineLoop()
        case .tyreSquealLoop: return makeTyreSquealLoop()
        case .brakeHissLoop: return makeBrakeHissLoop()
        case .windLoop: return makeWindLoop()
        case .surfLoop: return makeSurfLoop()
        case .cityBedLoop: return makeCityBedLoop()
        case .trafficNearLoop: return makeTrafficNearLoop()
        case .crowdNearLoop: return makeCrowdNearLoop()
        case .sirenLoop: return makeSirenLoop()
        case .helicopterLoop: return makeHelicopterLoop()
        case .hornLoop: return makeHornLoop()
        case .engineV8Loop: return makeEngineV8Loop()
        case .engineMotorcycleLoop: return makeEngineMotorcycleLoop()
        case .jump: return makeJump()
        case .land: return makeLand()
        case .doorOpen: return makeDoor(open: true)
        case .doorClose: return makeDoor(open: false)
        case .crashLight: return makeCrash(heavy: false)
        case .crashHeavy: return makeCrash(heavy: true)
        case .pedImpact: return makePedImpact()
        case .spikeHit: return makeSpikeHit()
        case .handbrake: return makeHandbrake()
        case .cashPickup: return makeCashPickup()
        case .shopPurchase: return makeShopPurchase()
        case .registerRob: return makeRegisterRob()
        case .missionStart: return makeMissionTone(kind: 0)
        case .missionComplete: return makeMissionTone(kind: 1)
        case .missionFail: return makeMissionTone(kind: 2)
        case .wantedStar: return makeWantedStar()
        case .phoneOpen: return makePhone(open: true)
        case .phoneClose: return makePhone(open: false)
        case .uiClick: return makeUIClick()
        case .trafficHonk: return makeTrafficHonk()
        case .gunshotPistol: return makeGunshot(heavy: false)
        case .gunshotShotgun: return makeGunshot(heavy: true)
        case .gunshotTail: return makeGunshotTail()
        case .impactMetal: return makeImpactMetal()
        case .impactGlass: return makeImpactGlass()
        case .punchHit: return makePunchHit()
        case .bodyHit: return makeBodyHit()
        case .policeShot: return makeGunshot(heavy: false, brighter: true)
        case .policeRadio: return makePoliceRadio()
        case .policePhoneCall: return makePolicePhoneCall()
        case .footstepAsphalt0, .footstepAsphalt1, .footstepAsphalt2:
            return makeFootstep(surface: .asphalt, variant: kind.rawValue - AudioBufferKind.footstepAsphalt0.rawValue)
        case .footstepPavement0, .footstepPavement1, .footstepPavement2:
            return makeFootstep(surface: .pavement, variant: kind.rawValue - AudioBufferKind.footstepPavement0.rawValue)
        case .footstepBoardwalk0, .footstepBoardwalk1, .footstepBoardwalk2:
            return makeFootstep(surface: .boardwalk, variant: kind.rawValue - AudioBufferKind.footstepBoardwalk0.rawValue)
        case .footstepSand0, .footstepSand1, .footstepSand2:
            return makeFootstep(surface: .sand, variant: kind.rawValue - AudioBufferKind.footstepSand0.rawValue)
        case .radioNeonCoast: return makeNeonCoast()
        case .radioMarisolBeats: return makeMarisolBeats()
        case .radioPalmsFM: return makePalmsFM()
        }
    }

    // MARK: Loops

    static func makeEngineLoop() -> [Float] {
        let n = frames(2.0)
        let fade = 2200
        var raw = [Float](repeating: 0.0, count: n + fade)
        let f0: Float = 40.0 // 4-cylinder thrum at 2400 rpm; engine rate 1.0
        for i in 0..<(n + fade) {
            let t = seconds(i)
            let wobble = 1.0 + 0.05 * sinf(twoPi * 5.0 * t)
            var value = 0.0 as Float
            value += 1.00 * sinf(twoPi * f0 * t)
            value += 0.55 * sinf(twoPi * f0 * 2.0 * t + 0.4)
            value += 0.32 * sinf(twoPi * f0 * 3.0 * t + 1.1)
            value += 0.20 * sinf(twoPi * f0 * 4.0 * t)
            value += 0.26 * sinf(twoPi * f0 * 0.5 * t + 0.2)
            let chatter = 1.0 + 0.18 * sinf(twoPi * 20.0 * t) * wobble
            let rough = noise(i, 7) * 0.10 * (0.6 + 0.4 * sinf(twoPi * 10.0 * t))
            raw[i] = value * chatter + rough
        }
        return normalized(seamless(raw, frames: n, fade: fade), peak: 0.70)
    }

    /// M11 V8 burble: low firing pulses with strong even harmonics.
    static func makeEngineV8Loop() -> [Float] {
        let n = frames(2.0)
        let fade = 2200
        var raw = [Float](repeating: 0.0, count: n + fade)
        let f0: Float = 30.0 // V8 throb; engine rate 1.0 at its varispeed scale
        for i in 0..<(n + fade) {
            let t = seconds(i)
            let wobble = 1.0 + 0.06 * sinf(twoPi * 4.0 * t)
            var value = 0.0 as Float
            value += 1.00 * sinf(twoPi * f0 * t)
            value += 0.82 * sinf(twoPi * f0 * 1.5 * t + 0.3)
            value += 0.62 * sinf(twoPi * f0 * 2.0 * t + 0.8)
            value += 0.42 * sinf(twoPi * f0 * 3.0 * t + 1.4)
            value += 0.26 * sinf(twoPi * f0 * 4.0 * t)
            value += 0.18 * sinf(twoPi * f0 * 6.0 * t + 0.6)
            value += 0.20 * sinf(twoPi * f0 * 0.5 * t + 0.1)
            let lope = 1.0 + 0.22 * sinf(twoPi * 8.0 * t) * wobble
            let rough = noise(i, 13) * 0.13 * (0.55 + 0.45 * sinf(twoPi * 6.0 * t))
            raw[i] = value * lope + rough
        }
        return normalized(seamless(raw, frames: n, fade: fade), peak: 0.76)
    }

    /// M11 motorcycle rev: higher, buzzing exhaust tone for the bike loop.
    static func makeEngineMotorcycleLoop() -> [Float] {
        let n = frames(1.6)
        let fade = 2200
        var raw = [Float](repeating: 0.0, count: n + fade)
        let f0: Float = 55.0
        for i in 0..<(n + fade) {
            let t = seconds(i)
            var value = 0.0 as Float
            value += 1.00 * sinf(twoPi * f0 * 1.5 * t)
            value += 0.70 * sinf(twoPi * f0 * 2.5 * t + 0.2)
            value += 0.52 * sinf(twoPi * f0 * 3.5 * t + 0.9)
            value += 0.36 * sinf(twoPi * f0 * 5.0 * t + 1.3)
            value += 0.24 * sinf(twoPi * f0 * 7.0 * t + 0.5)
            let buzz = 1.0 + 0.28 * sinf(twoPi * 24.0 * t) + 0.10 * sinf(twoPi * 48.0 * t)
            let rough = noise(i, 17) * 0.14 * (0.6 + 0.4 * sinf(twoPi * 16.0 * t))
            value += 0.18 * sinf(twoPi * 1120.0 * t + 0.4 * sinf(twoPi * 6.0 * t))
            raw[i] = value * buzz + rough
        }
        return normalized(seamless(raw, frames: n, fade: fade), peak: 0.68)
    }

    static func makeTyreSquealLoop() -> [Float] {
        let n = frames(1.0)
        let fade = 2200
        var raw = [Float](repeating: 0.0, count: n + fade)
        var squeakPhase: Float = 0.0
        for i in 0..<(n + fade) {
            let t = seconds(i)
            let bend = 1.0 + 0.035 * sinf(twoPi * 6.0 * t) + 0.015 * sinf(twoPi * 11.0 * t)
            squeakPhase += twoPi * 640.0 * bend / sampleRate
            let tone = sinf(squeakPhase) * 0.55 + sinf(squeakPhase * 2.0 + 0.6) * 0.25
                + sinf(squeakPhase * 3.0) * 0.12
            let flutter = 0.72 + 0.28 * sinf(twoPi * 3.0 * t)
            raw[i] = tone * flutter + noise(i, 21) * 0.08 * flutter
        }
        return normalized(seamless(raw, frames: n, fade: fade), peak: 0.62)
    }

    static func makeBrakeHissLoop() -> [Float] {
        let n = frames(0.8)
        let fade = 1800
        var raw = [Float](repeating: 0.0, count: n + fade)
        var prev: Float = 0.0
        for i in 0..<(n + fade) {
            let white = noise(i, 31)
            let high = white - prev * 0.72
            prev = white
            raw[i] = high * (0.82 + 0.18 * sinf(twoPi * 2.5 * seconds(i)))
        }
        return normalized(seamless(raw, frames: n, fade: fade), peak: 0.50)
    }

    static func makeWindLoop() -> [Float] {
        let n = frames(3.0)
        let fade = 4410
        var raw = [Float](repeating: 0.0, count: n + fade)
        var state: Float = 0.0
        for i in 0..<(n + fade) {
            let t = seconds(i)
            let white = noise(i, 41)
            state += 0.055 * (white - state)
            let gust = 0.62 + 0.22 * sinf(twoPi * (1.0 / 3.0) * t) + 0.13 * sinf(twoPi * (2.0 / 3.0) * t + 1.2)
            let airy = white * 0.18 * gust
            raw[i] = state * 2.4 * gust + airy
        }
        return normalized(seamless(raw, frames: n, fade: fade), peak: 0.56)
    }

    static func makeSurfLoop() -> [Float] {
        let n = frames(6.0)
        let fade = 6000
        var raw = [Float](repeating: 0.0, count: n + fade)
        var low: Float = 0.0
        var prevWhite: Float = 0.0
        for i in 0..<(n + fade) {
            let t = seconds(i)
            let white = noise(i, 51)
            low += 0.03 * (white - low)
            let high = white - prevWhite * 0.85
            prevWhite = white
            let swellPhase = 0.5 - 0.5 * cosf(twoPi * (2.0 / 6.0) * t)
            let crashEnv = powf(swellPhase, 2.2)
            let foamEnv = powf(swellPhase, 5.0)
            raw[i] = low * 1.8 * (0.45 + 0.55 * swellPhase) + high * 0.34 * foamEnv + white * 0.06 * crashEnv
        }
        return normalized(seamless(raw, frames: n, fade: fade), peak: 0.62)
    }

    static func makeCityBedLoop() -> [Float] {
        let n = frames(6.0)
        let fade = 4410
        var raw = [Float](repeating: 0.0, count: n + fade)
        var state: Float = 0.0
        for i in 0..<(n + fade) {
            let t = seconds(i)
            let white = noise(i, 61)
            state += 0.025 * (white - state)
            let hum = sinf(twoPi * 55.0 * t) * 0.22 + sinf(twoPi * 110.0 * t + 0.5) * 0.10
                + sinf(twoPi * 82.5 * t) * 0.07
            let drift = 0.75 + 0.25 * sinf(twoPi * (1.0 / 6.0) * t)
            let farTraffic = lowPassedNoiseValue(index: i, seed: 62, alpha: 0.012) * 0.9
            raw[i] = (hum * 0.55 + state * 3.2 + farTraffic * 0.5) * drift
        }
        return normalized(seamless(raw, frames: n, fade: fade), peak: 0.36)
    }

    static func lowPassedNoiseValue(index: Int, seed: Int, alpha: Float) -> Float {
        // A smooth pseudo-noise layer built from integer-cycle sines (loop safe).
        let t = seconds(index)
        return 0.50 * sinf(twoPi * 17.0 * t / 6.0 + Float(seed) * 0.37)
            + 0.30 * sinf(twoPi * 29.0 * t / 6.0 + Float(seed) * 1.13)
            + 0.20 * sinf(twoPi * 43.0 * t / 6.0 + Float(seed) * 2.07)
    }

    static func makeTrafficNearLoop() -> [Float] {
        let n = frames(4.0)
        let fade = 4410
        var raw = [Float](repeating: 0.0, count: n + fade)
        var state: Float = 0.0
        var phaseA: Float = 0.0
        var phaseB: Float = 0.0
        for i in 0..<(n + fade) {
            let t = seconds(i)
            let white = noise(i, 71)
            state += 0.045 * (white - state)
            phaseA += twoPi * (68.0 + 6.0 * sinf(twoPi * 0.25 * t)) / sampleRate
            phaseB += twoPi * (102.0 + 8.0 * sinf(twoPi * 0.5 * t + 0.7)) / sampleRate
            let mod = 0.65 + 0.20 * sinf(twoPi * 0.25 * t) + 0.15 * sinf(twoPi * 0.75 * t + 0.9)
            let engine = (sinf(phaseA) * 0.36 + sinf(phaseA * 2.0) * 0.16 + sinf(phaseB) * 0.22) * mod
            raw[i] = engine + state * 1.35 * (0.7 + 0.3 * mod)
        }
        return normalized(seamless(raw, frames: n, fade: fade), peak: 0.52)
    }

    static func makeCrowdNearLoop() -> [Float] {
        let n = frames(4.0)
        let fade = 4410
        var raw = [Float](repeating: 0.0, count: n + fade)
        var state1: Float = 0.0
        var state2: Float = 0.0
        for i in 0..<(n + fade) {
            let t = seconds(i)
            let white = noise(i, 81)
            state1 += 0.16 * (white - state1)
            state2 += 0.045 * (state1 - state2)
            let babble1 = 0.5 + 0.5 * sinf(twoPi * 2.25 * t + 0.2) * sinf(twoPi * 0.5 * t + 1.0)
            let babble2 = 0.5 + 0.5 * sinf(twoPi * 3.0 * t + 2.0) * sinf(twoPi * 0.75 * t)
            let envelope = 0.28 + 0.42 * abs(babble1) + 0.30 * abs(babble2)
            raw[i] = (state1 * 0.55 + state2 * 1.7) * envelope
        }
        return normalized(seamless(raw, frames: n, fade: fade), peak: 0.36)
    }

    static func makeSirenLoop() -> [Float] {
        let n = frames(1.6)
        var out = [Float](repeating: 0.0, count: n)
        let segment = Float(0.4)
        for i in 0..<n {
            let t = seconds(i)
            let segmentIndex = Int(t / segment)
            let local = t - Float(segmentIndex) * segment
            let baseFreq: Float = (segmentIndex % 2 == 0) ? 865.0 : 625.0
            let vibrato = 1.0 + 0.006 * sinf(twoPi * 5.5 * t)
            let phase = twoPi * baseFreq * vibrato * local
            let edge = min(local / 0.025, (segment - local) / 0.025)
            let env = AudioMath.clamp01(edge)
            let tone = sinf(phase) + 0.30 * sinf(phase * 2.0) + 0.12 * sinf(phase * 3.0)
            out[i] = tone * env
        }
        return normalized(out, peak: 0.60)
    }

    static func makeHelicopterLoop() -> [Float] {
        let n = frames(1.2)
        let fade = 2200
        var out = [Float](repeating: 0.0, count: n + fade)
        let rotor: Float = 12.5 // 15 whole cycles in 1.2 s
        for i in 0..<(n + fade) {
            let t = seconds(i)
            let bladePhase = twoPi * rotor * t
            let blade = powf(max(sinf(bladePhase), 0.0), 3.0)
            let chop = 0.55 + 0.45 * sinf(bladePhase - 0.6)
            let thump = sinf(bladePhase) * 0.42 + sinf(twoPi * 25.0 * t) * 0.20
            let whine = sinf(twoPi * 520.0 * t) * 0.10 + sinf(twoPi * 780.0 * t + 0.4) * 0.06
            let wash = noise(i, 91) * 0.12 * (0.4 + 0.6 * blade)
            out[i] = thump * 0.9 + blade * 0.35 + whine + wash * chop
        }
        return normalized(seamless(out, frames: n, fade: fade), peak: 0.62)
    }

    static func makeHornLoop() -> [Float] {
        let n = frames(0.6)
        var out = [Float](repeating: 0.0, count: n)
        for i in 0..<n {
            let t = seconds(i)
            let a = sinf(twoPi * 405.0 * t) + 0.35 * sinf(twoPi * 810.0 * t) + 0.14 * sinf(twoPi * 1215.0 * t)
            let b = sinf(twoPi * 510.0 * t) + 0.30 * sinf(twoPi * 1020.0 * t)
            out[i] = tanhf((a + b * 0.85) * 0.9)
        }
        return normalized(out, peak: 0.54)
    }

    // MARK: One-shot effects

    /// M11 short two-tone traffic horn burst.
    static func makeTrafficHonk() -> [Float] {
        let n = frames(0.55)
        var out = [Float](repeating: 0.0, count: n)
        for i in 0..<n {
            let t = seconds(i)
            let env = min(t * 80.0, 1.0) * min(max((0.55 - t) * 14.0, 0.0), 1.0)
            let a = sinf(twoPi * 440.0 * t) + 0.34 * sinf(twoPi * 880.0 * t) + 0.12 * sinf(twoPi * 1320.0 * t)
            let b = sinf(twoPi * 554.0 * t) + 0.30 * sinf(twoPi * 1108.0 * t)
            let pulse = 0.72 + 0.28 * sinf(twoPi * 11.0 * t)
            out[i] = tanhf((a + b * 0.9) * 0.8) * env * pulse
        }
        return finish(out, peak: 0.48, edgeFade: 64)
    }

    static func makeJump() -> [Float] {
        let n = frames(0.20)
        var out = [Float](repeating: 0.0, count: n)
        var phase: Float = 0.0
        var state: Float = 0.0
        for i in 0..<n {
            let t = seconds(i)
            let progress = t / 0.20
            let freq = 190.0 + 260.0 * min(progress * 1.6, 1.0)
            phase += twoPi * freq / sampleRate
            state += 0.20 * (noise(i, 101) - state)
            let env = min(t * 90.0, 1.0) * expf(-t * 13.0)
            out[i] = (sinf(phase) * 0.35 + state * 0.65) * env
        }
        return finish(out, peak: 0.40, edgeFade: 64)
    }

    static func makeLand() -> [Float] {
        let n = frames(0.24)
        var out = [Float](repeating: 0.0, count: n)
        var phase: Float = 0.0
        var state: Float = 0.0
        for i in 0..<n {
            let t = seconds(i)
            let freq = 58.0 + 80.0 * expf(-t * 30.0)
            phase += twoPi * freq / sampleRate
            state += 0.30 * (noise(i, 111) - state)
            let env = min(t * 220.0, 1.0) * expf(-t * 17.0)
            out[i] = (sinf(phase) * 0.80 + state * 0.55 + noise(i, 112) * 0.12 * expf(-t * 70.0)) * env
        }
        return finish(out, peak: 0.55, edgeFade: 96)
    }

    static func makeDoor(open: Bool) -> [Float] {
        let duration: Float = open ? 0.26 : 0.22
        let n = frames(duration)
        var out = [Float](repeating: 0.0, count: n)
        var phase: Float = 0.0
        for i in 0..<n {
            let t = seconds(i)
            let seed = open ? 121 : 131
            let latch = (noise(i, seed) * 0.55 + sinf(twoPi * 1850.0 * t) * 0.25) * expf(-t * 150.0)
            let latch2Start: Float = 0.055
            let t2 = t - latch2Start
            let latch2 = t2 >= 0.0 ? (noise(i, seed + 3) * 0.5) * expf(-t2 * 140.0) : 0.0
            if open {
                let freq = 175.0 + 95.0 * min(t / duration, 1.0)
                phase += twoPi * freq / sampleRate
                let creakEnv = min(t * 45.0, 1.0) * min((duration - t) * 22.0, 1.0)
                let creak = (sinf(phase) * 0.30 + sinf(phase * 2.0) * 0.12) * creakEnv
                out[i] = latch + latch2 * 0.6 + creak
            } else {
                let freq = 62.0 + 55.0 * expf(-t * 35.0)
                phase += twoPi * freq / sampleRate
                let thud = sinf(phase) * expf(-t * 22.0) * 0.85
                let metal = sinf(twoPi * 330.0 * t) * 0.18 * expf(-t * 40.0)
                out[i] = latch * 0.8 + latch2 + thud + metal
            }
        }
        return finish(out, peak: open ? 0.42 : 0.50, edgeFade: 64)
    }

    static func makeCrash(heavy: Bool) -> [Float] {
        let duration: Float = heavy ? 0.75 : 0.40
        let n = frames(duration)
        var out = [Float](repeating: 0.0, count: n)
        var lowPhase: Float = 0.0
        var state: Float = 0.0
        let partials: [Float] = heavy ? [196.0, 311.0, 523.0, 787.0, 1240.0, 1870.0] : [247.0, 412.0, 689.0, 1110.0]
        for i in 0..<n {
            let t = seconds(i)
            let white = noise(i, heavy ? 141 : 142)
            state += (heavy ? 0.22 : 0.32) * (white - state)
            let attack = min(t * 420.0, 1.0)
            let noiseEnv = expf(-t * (heavy ? 8.5 : 15.0)) * (heavy ? 1.1 : 0.75)
            var metal: Float = 0.0
            for p in partials.indices {
                let f = partials[p]
                let decay = (heavy ? 5.5 : 10.0) + Float(p) * 2.1
                metal += sinf(twoPi * f * t + Float(p) * 0.7) * expf(-t * decay) * (0.30 / (1.0 + Float(p) * 0.35))
            }
            var value = state * noiseEnv + white * 0.18 * expf(-t * 55.0) + metal * attack
            if heavy {
                let freq = 38.0 + 75.0 * expf(-t * 20.0)
                lowPhase += twoPi * freq / sampleRate
                value += sinf(lowPhase) * expf(-t * 7.0) * 0.95
                let glass = sinf(twoPi * 3100.0 * t) * 0.10 * expf(-t * 6.0) * (0.5 + 0.5 * sinf(twoPi * 23.0 * t))
                value += glass
            } else {
                let freq = 70.0 + 80.0 * expf(-t * 28.0)
                lowPhase += twoPi * freq / sampleRate
                value += sinf(lowPhase) * expf(-t * 15.0) * 0.45
            }
            out[i] = value * attack
        }
        return finish(out, peak: heavy ? 0.88 : 0.68, edgeFade: 128)
    }

    static func makePedImpact() -> [Float] {
        let n = frames(0.18)
        var out = [Float](repeating: 0.0, count: n)
        var phase: Float = 0.0
        var state: Float = 0.0
        for i in 0..<n {
            let t = seconds(i)
            let freq = 82.0 + 60.0 * expf(-t * 32.0)
            phase += twoPi * freq / sampleRate
            state += 0.16 * (noise(i, 151) - state)
            let env = min(t * 280.0, 1.0) * expf(-t * 21.0)
            out[i] = (sinf(phase) * 0.70 + state * 0.80) * env
        }
        return finish(out, peak: 0.52, edgeFade: 64)
    }

    static func makeSpikeHit() -> [Float] {
        let n = frames(0.40)
        var out = [Float](repeating: 0.0, count: n)
        var prev: Float = 0.0
        var phase: Float = 0.0
        for i in 0..<n {
            let t = seconds(i)
            let white = noise(i, 161)
            let high = white - prev * 0.80
            prev = white
            let popFreq = 150.0 + 180.0 * expf(-t * 45.0)
            phase += twoPi * popFreq / sampleRate
            let pop = sinf(phase) * expf(-t * 28.0) * 0.75
            let hiss = high * expf(-t * 7.5) * (0.55 + 0.25 * sinf(twoPi * 28.0 * t))
            out[i] = pop + hiss * 0.85
        }
        return finish(out, peak: 0.58, edgeFade: 128)
    }

    static func makeHandbrake() -> [Float] {
        let n = frames(0.30)
        var out = [Float](repeating: 0.0, count: n)
        var state: Float = 0.0
        for i in 0..<n {
            let t = seconds(i)
            state += 0.25 * (noise(i, 171) - state)
            var clicks: Float = 0.0
            for c in 0..<3 {
                let tc = t - Float(c) * 0.045
                if tc >= 0.0 && tc < 0.035 {
                    clicks += (noise(i, 172 + c) * 0.6 + sinf(twoPi * 940.0 * tc) * 0.4) * expf(-tc * 170.0)
                }
            }
            let skid = state * expf(-t * 9.0) * 0.6
            out[i] = clicks + skid
        }
        return finish(out, peak: 0.50, edgeFade: 64)
    }

    static func addBell(_ out: inout [Float], start: Float, freq: Float, duration: Float, gain: Float, decay: Float) {
        let startFrame = Int((start * sampleRate).rounded())
        let count = min(frames(duration), out.count - max(startFrame, 0))
        if startFrame < 0 || count <= 0 { return }
        for i in 0..<count {
            let t = seconds(i)
            let env = min(t * 700.0, 1.0) * expf(-t * decay)
            let tone = sinf(twoPi * freq * t) * 0.65 + sinf(twoPi * freq * 2.01 * t) * 0.25
                + sinf(twoPi * freq * 3.02 * t) * 0.10
            out[startFrame + i] += tone * env * gain
        }
    }

    static func addTone(_ out: inout [Float], start: Float, duration: Float, freq: Float, gain: Float, waveform: Int) {
        let startFrame = Int((start * sampleRate).rounded())
        let count = min(frames(duration), out.count - max(startFrame, 0))
        if startFrame < 0 || count <= 0 { return }
        let attack = min(0.012, duration * 0.25)
        let release = min(0.05, duration * 0.35)
        for i in 0..<count {
            let t = seconds(i)
            var env = min(t / attack, 1.0)
            env *= min((duration - t) / release, 1.0)
            let phase = twoPi * freq * t
            var v = sinf(phase)
            if waveform == 1 {
                v = sinf(phase) * 0.7 + sinf(phase * 2.0) * 0.25 + sinf(phase * 3.0) * 0.12
            } else if waveform == 2 {
                v = sinf(phase) * 0.6 + sinf(phase * 2.0) * 0.3
            }
            out[startFrame + i] += v * env * gain
        }
    }

    static func makeCashPickup() -> [Float] {
        let n = frames(0.30)
        var out = [Float](repeating: 0.0, count: n)
        addBell(&out, start: 0.0, freq: 1318.5, duration: 0.28, gain: 0.65, decay: 14.0)
        addBell(&out, start: 0.085, freq: 1760.0, duration: 0.21, gain: 0.55, decay: 16.0)
        addTone(&out, start: 0.0, duration: 0.03, freq: 2600.0, gain: 0.20, waveform: 0)
        return finish(out, peak: 0.46, edgeFade: 64)
    }

    static func makeShopPurchase() -> [Float] {
        let n = frames(0.38)
        var out = [Float](repeating: 0.0, count: n)
        addTone(&out, start: 0.0, duration: 0.04, freq: 520.0, gain: 0.30, waveform: 0)
        addBell(&out, start: 0.04, freq: 1568.0, duration: 0.32, gain: 0.55, decay: 11.5)
        addBell(&out, start: 0.11, freq: 2093.0, duration: 0.26, gain: 0.45, decay: 13.0)
        return finish(out, peak: 0.48, edgeFade: 64)
    }

    static func makeRegisterRob() -> [Float] {
        let n = frames(0.42)
        var out = [Float](repeating: 0.0, count: n)
        var state: Float = 0.0
        for i in 0..<n {
            let t = seconds(i)
            state += 0.35 * (noise(i, 181) - state)
            let slide = state * min(t * 35.0, 1.0) * expf(-t * 16.0) * 0.55
            out[i] += slide
        }
        addBell(&out, start: 0.07, freq: 1174.7, duration: 0.32, gain: 0.50, decay: 11.0)
        addBell(&out, start: 0.14, freq: 1568.0, duration: 0.26, gain: 0.40, decay: 13.0)
        addBell(&out, start: 0.22, freq: 2349.3, duration: 0.16, gain: 0.20, decay: 20.0)
        return finish(out, peak: 0.50, edgeFade: 64)
    }

    static func makeMissionTone(kind: Int) -> [Float] {
        let duration: Float = kind == 0 ? 0.45 : (kind == 1 ? 0.60 : 0.55)
        let n = frames(duration)
        var out = [Float](repeating: 0.0, count: n)
        if kind == 0 {
            addTone(&out, start: 0.00, duration: 0.16, freq: 440.0, gain: 0.42, waveform: 1)
            addTone(&out, start: 0.10, duration: 0.16, freq: 554.37, gain: 0.42, waveform: 1)
            addTone(&out, start: 0.20, duration: 0.24, freq: 659.25, gain: 0.46, waveform: 1)
        } else if kind == 1 {
            let notes: [Float] = [523.25, 659.25, 783.99, 1046.5]
            for i in 0..<notes.count {
                addTone(&out, start: Float(i) * 0.085, duration: 0.30, freq: notes[i], gain: 0.36, waveform: 1)
            }
            addBell(&out, start: 0.26, freq: 1046.5, duration: 0.34, gain: 0.35, decay: 7.0)
        } else {
            addTone(&out, start: 0.00, duration: 0.22, freq: 392.0, gain: 0.40, waveform: 2)
            addTone(&out, start: 0.14, duration: 0.22, freq: 329.63, gain: 0.40, waveform: 2)
            addTone(&out, start: 0.28, duration: 0.27, freq: 261.63, gain: 0.42, waveform: 2)
        }
        return finish(out, peak: 0.48, edgeFade: 128)
    }

    static func makeWantedStar() -> [Float] {
        let n = frames(0.28)
        var out = [Float](repeating: 0.0, count: n)
        var phase: Float = 0.0
        for i in 0..<n {
            let t = seconds(i)
            let progress = t / 0.28
            let freq = 720.0 + 420.0 * min(progress * 1.4, 1.0)
            phase += twoPi * freq / sampleRate
            let env = min(t * 160.0, 1.0) * expf(-t * 8.5)
            let tick = noise(i, 191) * expf(-t * 120.0) * 0.25
            out[i] = (sinf(phase) * 0.55 + sinf(phase * 2.0) * 0.18) * env + tick
        }
        return finish(out, peak: 0.46, edgeFade: 64)
    }

    static func makePhone(open: Bool) -> [Float] {
        let duration: Float = 0.16
        let n = frames(duration)
        var out = [Float](repeating: 0.0, count: n)
        var phase: Float = 0.0
        for i in 0..<n {
            let t = seconds(i)
            let progress = min(t / 0.12, 1.0)
            let freq: Float = open ? (520.0 + 380.0 * progress) : (900.0 - 380.0 * progress)
            phase += twoPi * freq / sampleRate
            let env = min(t * 180.0, 1.0) * expf(-t * 16.0)
            let tap = noise(i, open ? 201 : 202) * expf(-t * 210.0) * 0.45
            out[i] = sinf(phase) * 0.42 * env + tap
        }
        return finish(out, peak: 0.34, edgeFade: 64)
    }

    static func makeUIClick() -> [Float] {
        let n = frames(0.06)
        var out = [Float](repeating: 0.0, count: n)
        for i in 0..<n {
            let t = seconds(i)
            let env = expf(-t * 120.0)
            out[i] = (sinf(twoPi * 1450.0 * t) * 0.55 + noise(i, 211) * 0.35) * env
        }
        return finish(out, peak: 0.28, edgeFade: 32)
    }

    static func makeGunshot(heavy: Bool, brighter: Bool = false) -> [Float] {
        let duration: Float = heavy ? 0.55 : 0.26
        let n = frames(duration)
        var out = [Float](repeating: 0.0, count: n)
        var lowPhase: Float = 0.0
        var state: Float = 0.0
        for i in 0..<n {
            let t = seconds(i)
            let white = noise(i, heavy ? 301 : (brighter ? 305 : 302))
            state += (heavy ? 0.16 : 0.30) * (white - state)
            let attack = min(t * 900.0, 1.0)
            let crack = white * 0.85 * expf(-t * (heavy ? 42.0 : 68.0))
            let bodyNoise = state * expf(-t * (heavy ? 9.0 : 19.0)) * (heavy ? 1.25 : 0.72)
            let freq = (heavy ? 42.0 : 88.0) + (heavy ? 55.0 : 120.0) * expf(-t * 32.0)
            lowPhase += twoPi * freq / sampleRate
            let thump = sinf(lowPhase) * expf(-t * (heavy ? 8.5 : 22.0)) * (heavy ? 1.1 : 0.55)
            var value = crack + bodyNoise + thump
            if heavy {
                value += white * 0.25 * expf(-t * 12.0) * (0.6 + 0.4 * sinf(twoPi * 31.0 * t))
            }
            out[i] = value * attack
        }
        return finish(out, peak: heavy ? 0.95 : 0.82, edgeFade: 64)
    }

    static func makeGunshotTail() -> [Float] {
        let n = frames(0.90)
        var out = [Float](repeating: 0.0, count: n)
        var state: Float = 0.0
        for i in 0..<n {
            let t = seconds(i)
            let white = noise(i, 303)
            state += 0.035 * (white - state)
            let slap = expf(-t * 18.0) * 0.35
            let roll = expf(-t * 3.6) * 0.65
            out[i] = (state * roll + noise(i, 304) * slap) * min(t * 60.0, 1.0)
        }
        return finish(out, peak: 0.36, edgeFade: 512)
    }

    static func makeImpactMetal() -> [Float] {
        let n = frames(0.22)
        var out = [Float](repeating: 0.0, count: n)
        for i in 0..<n {
            let t = seconds(i)
            let white = noise(i, 311)
            let ring = sinf(twoPi * 1840.0 * t) * 0.5 + sinf(twoPi * 2670.0 * t) * 0.3 + sinf(twoPi * 3920.0 * t) * 0.2
            out[i] = (ring * expf(-t * 24.0) + white * 0.55 * expf(-t * 55.0)) * min(t * 500.0, 1.0)
        }
        return finish(out, peak: 0.60, edgeFade: 96)
    }

    static func makeImpactGlass() -> [Float] {
        let n = frames(0.35)
        var out = [Float](repeating: 0.0, count: n)
        var state: Float = 0.0
        for i in 0..<n {
            let t = seconds(i)
            let white = noise(i, 321)
            state += 0.45 * (white - state)
            let shards = sinf(twoPi * 4200.0 * t + sinf(t * 37.0)) * expf(-t * 9.0) * (0.5 + 0.5 * sinf(twoPi * 29.0 * t))
            out[i] = state * 0.55 * expf(-t * 16.0) + shards * 0.22 + white * 0.25 * expf(-t * 80.0)
        }
        return finish(out, peak: 0.55, edgeFade: 128)
    }

    static func makePunchHit() -> [Float] {
        let n = frames(0.16)
        var out = [Float](repeating: 0.0, count: n)
        var state: Float = 0.0
        var phase: Float = 0.0
        for i in 0..<n {
            let t = seconds(i)
            let white = noise(i, 331)
            state += 0.25 * (white - state)
            phase += twoPi * (130.0 + 70.0 * expf(-t * 42.0)) / sampleRate
            out[i] = (state * 0.55 + white * 0.4) * expf(-t * 44.0) + sinf(phase) * expf(-t * 30.0) * 0.55
        }
        return finish(out, peak: 0.62, edgeFade: 64)
    }

    static func makeBodyHit() -> [Float] {
        let n = frames(0.24)
        var out = [Float](repeating: 0.0, count: n)
        var state: Float = 0.0
        var phase: Float = 0.0
        for i in 0..<n {
            let t = seconds(i)
            let white = noise(i, 341)
            state += 0.12 * (white - state)
            phase += twoPi * (82.0 + 40.0 * expf(-t * 30.0)) / sampleRate
            out[i] = state * 0.75 * expf(-t * 22.0) + sinf(phase) * expf(-t * 18.0) * 0.62
        }
        return finish(out, peak: 0.66, edgeFade: 96)
    }

    static func makePoliceRadio() -> [Float] {
        let n = frames(0.45)
        var out = [Float](repeating: 0.0, count: n)
        var state: Float = 0.0
        for i in 0..<n {
            let t = seconds(i)
            let white = noise(i, 351)
            state += 0.35 * (white - state)
            let gate: Float = (t > 0.04 && t < 0.09) || (t > 0.16 && t < 0.30) ? 1.0 : 0.0
            let chirp = sinf(twoPi * (1150.0 + 260.0 * sinf(t * 22.0)) * t) * 0.35
            out[i] = (state * 0.55 + chirp) * gate * min(t * 40.0, 1.0)
        }
        return finish(out, peak: 0.48, edgeFade: 96)
    }

    static func makePolicePhoneCall() -> [Float] {
        let n = frames(0.60)
        var out = [Float](repeating: 0.0, count: n)
        for i in 0..<n {
            let t = seconds(i)
            let ringPhase: Float = (t.truncatingRemainder(dividingBy: 0.24)) / 0.24
            let gate: Float = ringPhase < 0.62 ? 1.0 : 0.0
            let ring = sinf(twoPi * 880.0 * t) * 0.55 + sinf(twoPi * 1320.0 * t) * 0.30
            out[i] = ring * gate * expf(-t * 0.7) * min(t * 80.0, 1.0)
        }
        return finish(out, peak: 0.55, edgeFade: 128)
    }

    static func makeFootstep(surface: GroundSurface, variant: Int) -> [Float] {
        let duration: Float = surface == .sand ? 0.20 : 0.18
        let n = frames(duration)
        var out = [Float](repeating: 0.0, count: n)
        let seed = 300 + surface.rawValue * 29 + variant * 7
        let alpha: Float
        let thumpFreq: Float
        let clickAmount: Float
        let noiseAmount: Float
        let decay: Float
        switch surface {
        case .sand:
            alpha = 0.065; thumpFreq = 66.0; clickAmount = 0.05; noiseAmount = 0.62; decay = 20.0
        case .asphalt:
            alpha = 0.50; thumpFreq = 102.0; clickAmount = 0.20; noiseAmount = 0.55; decay = 32.0
        case .pavement:
            alpha = 0.38; thumpFreq = 122.0; clickAmount = 0.30; noiseAmount = 0.55; decay = 34.0
        case .boardwalk:
            alpha = 0.20; thumpFreq = 152.0; clickAmount = 0.34; noiseAmount = 0.34; decay = 29.0
        }
        let variantPitch = 1.0 + (Float(variant) - 1.0) * 0.055
        var state: Float = 0.0
        var phase: Float = 0.0
        for i in 0..<n {
            let t = seconds(i)
            let white = noise(i, seed + variant)
            state += alpha * (white - state)
            let freq = thumpFreq * variantPitch * (1.0 - 0.22 * min(t / 0.08, 1.0))
            phase += twoPi * freq / sampleRate
            let attack = min(t * 260.0, 1.0)
            let env = expf(-t * decay)
            let thump = sinf(phase) * expf(-t * (surface == .sand ? 30.0 : 46.0))
            let click = clickAmount * white * expf(-t * 115.0)
            out[i] = (state * noiseAmount + thump * 0.52 + click) * attack * env
        }
        let peak: Float = surface == .sand ? 0.42 : 0.50
        return finish(out, peak: peak, edgeFade: 64)
    }

    // MARK: Music building blocks

    static func addKick(_ out: inout [Float], at start: Float, gain: Float, duration: Float = 0.30) {
        let n = out.count
        let startFrame = Int((start * sampleRate).rounded())
        let count = min(frames(duration), n - max(startFrame, 0))
        guard startFrame >= 0, startFrame < n, count > 0 else { return }
        var phase: Float = 0.0
        for i in 0..<count {
            let t = seconds(i)
            let freq = 48.0 + 92.0 * expf(-t * 38.0)
            phase += twoPi * freq / sampleRate
            let env = min(t * 380.0, 1.0) * expf(-t * 15.0)
            let click = noise(i, 601) * 0.18 * expf(-t * 150.0)
            out[startFrame + i] += (sinf(phase) * 0.95 + click) * env * gain
        }
    }

    static func addSnare(_ out: inout [Float], at start: Float, gain: Float, seed: Int, duration: Float = 0.20) {
        let n = out.count
        let startFrame = Int((start * sampleRate).rounded())
        let count = min(frames(duration), n - max(startFrame, 0))
        guard startFrame >= 0, startFrame < n, count > 0 else { return }
        var prev: Float = 0.0
        for i in 0..<count {
            let t = seconds(i)
            let white = noise(i, seed)
            let bright = white - prev * 0.35
            prev = white
            let body = sinf(twoPi * 188.0 * t) * 0.45 + sinf(twoPi * 278.0 * t) * 0.20
            let env = min(t * 600.0, 1.0) * expf(-t * 17.0)
            out[startFrame + i] += (bright * 0.62 + body) * env * gain
        }
    }

    static func addHat(_ out: inout [Float], at start: Float, gain: Float, decay: Float, seed: Int, open: Bool = false) {
        let duration: Float = open ? 0.16 : 0.06
        let n = out.count
        let startFrame = Int((start * sampleRate).rounded())
        let count = min(frames(duration), n - max(startFrame, 0))
        guard startFrame >= 0, startFrame < n, count > 0 else { return }
        var prev: Float = 0.0
        for i in 0..<count {
            let t = seconds(i)
            let white = noise(i, seed)
            let high = white - prev * 0.86
            prev = white
            let env = min(t * 900.0, 1.0) * expf(-t * decay)
            out[startFrame + i] += high * env * gain
        }
    }

    static func addBass(
        _ out: inout [Float], at start: Float, duration: Float,
        frequency: Float, gain: Float, decay: Float, waveform: Int = 0
    ) {
        let n = out.count
        let startFrame = Int((start * sampleRate).rounded())
        let count = min(frames(duration), n - max(startFrame, 0))
        guard startFrame >= 0, startFrame < n, count > 0 else { return }
        let attack = min(0.012, duration * 0.2)
        let release = min(0.045, duration * 0.3)
        for i in 0..<count {
            let t = seconds(i)
            var env = min(t / attack, 1.0) * min((duration - t) / release, 1.0)
            env *= expf(-t * decay)
            let phase = twoPi * frequency * t
            var v: Float
            if waveform == 1 {
                v = sinf(phase) * 0.9 + sinf(phase * 2.0) * 0.25
            } else {
                v = sinf(phase) + 0.34 * sinf(phase * 2.0) + 0.18 * sinf(phase * 3.0)
                    + 0.10 * sinf(phase * 4.0)
                v = tanhf(v * 1.25) * 0.82
            }
            out[startFrame + i] += v * env * gain
        }
    }

    static func addPadChord(
        _ out: inout [Float], at start: Float, duration: Float,
        notes: [Float], gain: Float
    ) {
        guard !notes.isEmpty else { return }
        let n = out.count
        let startFrame = Int((start * sampleRate).rounded())
        let count = min(frames(duration), n - max(startFrame, 0))
        guard startFrame >= 0, startFrame < n, count > 0 else { return }
        let attack = min(0.35, duration * 0.25)
        let release = min(0.45, duration * 0.3)
        let perNote = gain / sqrtf(Float(notes.count))
        for freqIndex in notes.indices {
            let base = midi(notes[freqIndex])
            let detune = 0.004 * (Float(freqIndex % 2 == 0 ? 1 : -1))
            let phaseA0 = twoPi * base * (1.0 + detune) / sampleRate
            let phaseB0 = twoPi * base * (1.0 - detune * 0.7) / sampleRate
            for i in 0..<count {
                let t = seconds(i)
                var env = min(t / attack, 1.0)
                env *= min((duration - t) / release, 1.0)
                let a = phaseA0 * Float(i)
                let b = phaseB0 * Float(i)
                let va = sinf(a) + 0.22 * sinf(a * 2.0) + 0.08 * sinf(a * 3.0)
                let vb = sinf(b + 0.3) + 0.16 * sinf(b * 2.0)
                out[startFrame + i] += (va + vb) * 0.5 * env * perNote
            }
        }
    }

    static func addPluck(
        _ out: inout [Float], at start: Float, duration: Float,
        frequency: Float, gain: Float, decay: Float, seed: Int
    ) {
        let n = out.count
        let startFrame = Int((start * sampleRate).rounded())
        let count = min(frames(duration), n - max(startFrame, 0))
        guard startFrame >= 0, startFrame < n, count > 0 else { return }
        let attackNoise = noise(startFrame &* 31 &+ seed, seed) * 0.14
        for i in 0..<count {
            let t = seconds(i)
            let phase = twoPi * frequency * t
            var v: Float = 0.0
            var amplitude: Float = 1.0
            for h in 1...4 {
                let fh = Float(h)
                v += sinf(phase * fh) * amplitude * expf(-t * decay * (0.55 + 0.35 * fh))
                amplitude *= 0.58
            }
            var env = min(t * 550.0, 1.0) * expf(-t * decay * 0.65)
            env *= min((duration - t) / min(0.035, duration * 0.3), 1.0)
            let attack = attackNoise * expf(-t * 260.0)
            out[startFrame + i] += (v * 0.62 + attack) * env * gain
        }
    }

    static func addLead(
        _ out: inout [Float], at start: Float, duration: Float,
        frequency: Float, gain: Float, waveform: Int = 0
    ) {
        let n = out.count
        let startFrame = Int((start * sampleRate).rounded())
        let count = min(frames(duration), n - max(startFrame, 0))
        guard startFrame >= 0, startFrame < n, count > 0 else { return }
        let attack = min(0.025, duration * 0.2)
        let release = min(0.07, duration * 0.3)
        var phase: Float = 0.0
        for i in 0..<count {
            let t = seconds(i)
            var env = min(t / attack, 1.0) * min((duration - t) / release, 1.0)
            env *= 0.86 + 0.14 * sinf(twoPi * 5.2 * t)
            let vibrato = 1.0 + 0.006 * sinf(twoPi * 5.3 * t)
            phase += twoPi * frequency * vibrato / sampleRate
            var v: Float
            if waveform == 1 {
                v = sinf(phase) * 0.8 + sinf(phase * 2.0) * 0.18
            } else if waveform == 2 {
                v = sinf(phase) * 0.65 + sinf(phase * 2.0) * 0.25 + sinf(phase * 3.0) * 0.12
            } else {
                v = sinf(phase) + 0.38 * sinf(phase * 2.0) + 0.16 * sinf(phase * 3.0)
                    + 0.07 * sinf(phase * 4.0)
            }
            out[startFrame + i] += v * env * gain
        }
    }

    static func addFlute(
        _ out: inout [Float], at start: Float, duration: Float,
        frequency: Float, gain: Float, seed: Int
    ) {
        let n = out.count
        let startFrame = Int((start * sampleRate).rounded())
        let count = min(frames(duration), n - max(startFrame, 0))
        guard startFrame >= 0, startFrame < n, count > 0 else { return }
        let attack = min(0.06, duration * 0.3)
        let release = min(0.10, duration * 0.3)
        var phase: Float = 0.0
        var breath: Float = 0.0
        for i in 0..<count {
            let t = seconds(i)
            var env = min(t / attack, 1.0) * min((duration - t) / release, 1.0)
            env *= 0.85 + 0.15 * sinf(twoPi * 4.7 * t + 0.4)
            let vibrato = 1.0 + 0.007 * sinf(twoPi * 5.1 * t)
            phase += twoPi * frequency * vibrato / sampleRate
            breath += 0.12 * (noise(startFrame + i, seed) - breath)
            let tone = sinf(phase) + 0.18 * sinf(phase * 2.0) + 0.06 * sinf(phase * 3.0)
            out[startFrame + i] += (tone * 0.8 + breath * 0.55) * env * gain
        }
    }

    // MARK: Original radio tracks

    static func makeNeonCoast() -> [Float] {
        let beat: Float = 60.0 / 112.0
        let bar = beat * 4.0
        let total = musicFrameCount(style: .synthwave)
        var out = [Float](repeating: 0.0, count: total)
        let roots: [Float] = [33.0, 29.0, 36.0, 31.0]
        let chords: [[Float]] = [
            [57.0, 60.0, 64.0, 69.0],
            [53.0, 57.0, 60.0, 65.0],
            [48.0, 55.0, 60.0, 64.0],
            [55.0, 59.0, 62.0, 67.0]
        ]
        let arps: [[Float]] = [
            [69.0, 72.0, 76.0, 81.0],
            [65.0, 69.0, 72.0, 77.0],
            [67.0, 72.0, 76.0, 79.0],
            [67.0, 71.0, 74.0, 79.0]
        ]
        let arpPattern: [Int] = [0, 1, 2, 3, 2, 1, 2, 3, 0, 2, 1, 3, 2, 3, 1, 2]
        for barIndex in 0..<4 {
            let barStart = Float(barIndex) * bar
            let padNotes = chords[barIndex]
            addPadChord(&out, at: barStart, duration: bar - 0.03, notes: padNotes, gain: 0.22)
            for step in 0..<8 {
                let st = barStart + Float(step) * beat * 0.5
                let offset: Float = (step == 3 || step == 5 || step == 7) ? 12.0 : 0.0
                let freq = midi(roots[barIndex] + offset)
                addBass(&out, at: st, duration: beat * 0.46, frequency: freq, gain: step % 2 == 0 ? 0.44 : 0.34, decay: 1.4)
            }
            for b in 0..<4 {
                let bt = barStart + Float(b) * beat
                if b == 0 || b == 2 { addKick(&out, at: bt, gain: 0.62) }
                if b == 1 || b == 3 {
                    addSnare(&out, at: bt, gain: 0.34, seed: 400 + barIndex * 4 + b)
                }
                addHat(&out, at: bt, gain: 0.16, decay: 80.0, seed: 430 + barIndex * 8 + b)
                addHat(&out, at: bt + beat * 0.5, gain: 0.23, decay: 36.0, seed: 460 + barIndex * 8 + b, open: true)
            }
            addKick(&out, at: barStart + beat * 3.5, gain: 0.30)
            let arp = arps[barIndex]
            for step in 0..<16 {
                let note = arp[arpPattern[step % arpPattern.count] % arp.count]
                let st = barStart + Float(step) * beat * 0.25
                addPluck(&out, at: st, duration: beat * 0.42, frequency: midi(note), gain: step % 4 == 0 ? 0.17 : 0.12, decay: 8.5, seed: 480 + barIndex)
            }
        }
        // Original lead phrase over four bars (A minor / F / C / G colour).
        let leadNotes: [(Float, Float, Float)] = [
            (0.0, 1.25, 76.0), (1.25, 0.5, 74.0), (1.75, 1.0, 72.0), (2.75, 1.0, 69.0),
            (4.0, 1.25, 72.0), (5.25, 0.5, 69.0), (5.75, 1.0, 65.0), (6.75, 1.0, 69.0),
            (8.0, 0.75, 76.0), (8.75, 0.5, 79.0), (9.25, 0.75, 76.0), (10.0, 1.5, 72.0), (11.5, 0.45, 74.0),
            (12.0, 1.25, 74.0), (13.25, 0.5, 71.0), (13.75, 1.0, 74.0), (14.75, 1.0, 67.0)
        ]
        for note in leadNotes {
            addLead(&out, at: note.0 * beat, duration: note.1 * beat * 0.90, frequency: midi(note.2), gain: 0.15, waveform: 0)
        }
        return finish(out, peak: 0.84, edgeFade: 128)
    }

    static func makeMarisolBeats() -> [Float] {
        let beat: Float = 60.0 / 88.0
        let bar = beat * 4.0
        let total = musicFrameCount(style: .hipHop)
        var out = [Float](repeating: 0.0, count: total)
        let roots: [Float] = [33.0, 29.0, 38.0, 28.0]
        let chords: [[Float]] = [
            [57.0, 60.0, 64.0, 67.0],
            [53.0, 57.0, 60.0, 64.0],
            [50.0, 53.0, 57.0, 60.0],
            [52.0, 55.0, 59.0, 62.0]
        ]
        let kickBeats: [Float] = [0.0, 1.75, 2.5, 3.25]
        for barIndex in 0..<4 {
            let barStart = Float(barIndex) * bar
            addPadChord(&out, at: barStart, duration: bar - 0.04, notes: chords[barIndex], gain: 0.16)
            // Warm electric-piano chord stabs.
            let stabTimes: [Float] = [0.5, 1.25, 2.75]
            for (stabIndex, stabBeat) in stabTimes.enumerated() {
                let st = barStart + stabBeat * beat
                for note in chords[barIndex] {
                    addPluck(&out, at: st, duration: beat * 0.85, frequency: midi(note), gain: 0.115, decay: 4.2, seed: 700 + barIndex * 10 + stabIndex)
                }
            }
            for (kickIndex, kickBeat) in kickBeats.enumerated() {
                let kt = barStart + kickBeat * beat
                addKick(&out, at: kt, gain: kickIndex == 0 ? 0.68 : 0.56, duration: 0.34)
                let bassFreq = midi(roots[barIndex] + (kickIndex == 2 ? 12.0 : 0.0))
                let bassLength: Float = kickIndex == 0 ? 1.1 : (kickIndex == 2 ? 0.75 : 0.42)
                addBass(&out, at: kt, duration: bassLength * beat, frequency: bassFreq, gain: 0.48, decay: 0.9, waveform: 1)
            }
            addSnare(&out, at: barStart + beat, gain: 0.42, seed: 720 + barIndex * 4, duration: 0.24)
            addSnare(&out, at: barStart + beat * 3.0, gain: 0.44, seed: 724 + barIndex * 4, duration: 0.24)
            for step in 0..<8 {
                let swing: Float = step % 2 == 1 ? 0.085 : 0.0
                let ht = barStart + (Float(step) * 0.5 + swing) * beat
                let gain: Float = step == 3 || step == 7 ? 0.20 : (step % 2 == 0 ? 0.15 : 0.11)
                addHat(&out, at: ht, gain: gain, decay: step == 7 ? 30.0 : 90.0, seed: 740 + barIndex * 8 + step, open: step == 7)
            }
            // Small rim click on the off beat.
            let rimTime = barStart + 2.0 * beat
            let rimFrame = Int((rimTime * sampleRate).rounded())
            let rimCount = min(frames(0.05), total - max(rimFrame, 0))
            if rimFrame >= 0 && rimFrame < total && rimCount > 0 {
                for i in 0..<rimCount {
                    let t = seconds(i)
                    let env = expf(-t * 140.0)
                    out[rimFrame + i] += (sinf(twoPi * 760.0 * t) * 0.6 + noise(i, 770 + barIndex) * 0.4) * env * 0.16
                }
            }
        }
        // Sparse original muted lead.
        let leadNotes: [(Float, Float, Float)] = [
            (2.5, 0.75, 64.0), (3.25, 0.5, 67.0), (3.75, 0.9, 69.0),
            (6.5, 0.75, 65.0), (7.25, 0.5, 64.0), (7.75, 0.9, 60.0),
            (10.5, 0.75, 62.0), (11.25, 0.5, 65.0), (11.75, 0.9, 69.0),
            (14.5, 0.75, 67.0), (15.25, 0.6, 64.0)
        ]
        for note in leadNotes {
            addLead(&out, at: note.0 * beat, duration: note.1 * beat, frequency: midi(note.2), gain: 0.14, waveform: 1)
        }
        // Soft vinyl crackle bed.
        var crackleState: Float = 0.0
        for i in 0..<total {
            let white = noise(i, 790)
            crackleState += 0.035 * (white - crackleState)
            let pop = (noise(i, 791) > 0.985 ? noise(i, 792) * 0.25 : 0.0)
            out[i] += crackleState * 0.25 + pop * 0.10
        }
        return finish(out, peak: 0.84, edgeFade: 128)
    }

    static func makePalmsFM() -> [Float] {
        let beat: Float = 60.0 / 100.0
        let bar = beat * 4.0
        let total = musicFrameCount(style: .latinChill)
        var out = [Float](repeating: 0.0, count: total)
        let roots: [Float] = [38.0, 31.0, 36.0, 33.0] // D2, G1, C2, A1
        let chords: [[Float]] = [
            [50.0, 57.0, 60.0, 65.0],       // Dm7
            [55.0, 59.0, 62.0, 65.0],       // G7
            [48.0, 52.0, 55.0, 59.0],       // Cmaj7
            [57.0, 60.0, 64.0, 67.0]        // Am7
        ]
        let arps: [[Float]] = [
            [62.0, 65.0, 69.0, 72.0, 74.0, 72.0, 69.0, 65.0],
            [59.0, 62.0, 65.0, 67.0, 71.0, 67.0, 65.0, 62.0],
            [55.0, 59.0, 64.0, 67.0, 71.0, 67.0, 64.0, 59.0],
            [57.0, 60.0, 64.0, 67.0, 69.0, 67.0, 64.0, 60.0]
        ]
        let compBeats: [Float] = [0.75, 1.5, 2.25, 3.0, 3.5]
        for barIndex in 0..<4 {
            let barStart = Float(barIndex) * bar
            addPadChord(&out, at: barStart, duration: bar - 0.05, notes: chords[barIndex], gain: 0.17)
            let arp = arps[barIndex]
            for step in 0..<8 {
                let st = barStart + Float(step) * 0.5 * beat
                addPluck(&out, at: st, duration: beat * 0.72, frequency: midi(arp[step]), gain: step % 4 == 0 ? 0.22 : 0.17, decay: 4.6, seed: 800 + barIndex * 8 + step)
            }
            // Gentle nylon chord comping.
            for (cIndex, compBeat) in compBeats.enumerated() {
                let st = barStart + compBeat * beat
                for note in chords[barIndex] {
                    addPluck(&out, at: st, duration: beat * 0.42, frequency: midi(note), gain: 0.085, decay: 6.5, seed: 830 + barIndex * 10 + cIndex)
                }
            }
            // Bossa-style bass.
            addBass(&out, at: barStart, duration: beat * 1.55, frequency: midi(roots[barIndex]), gain: 0.42, decay: 1.2, waveform: 1)
            addBass(&out, at: barStart + beat * 2.5, duration: beat * 0.9, frequency: midi(roots[barIndex] + 7.0), gain: 0.34, decay: 1.6, waveform: 1)
            addBass(&out, at: barStart + beat * 3.5, duration: beat * 0.42, frequency: midi(roots[barIndex]), gain: 0.30, decay: 2.4, waveform: 1)
            // Soft shaker on sixteenths.
            for step in 0..<16 {
                let st = barStart + Float(step) * 0.25 * beat
                let gain: Float = step % 4 == 0 ? 0.11 : (step % 2 == 0 ? 0.075 : 0.055)
                addHat(&out, at: st, gain: gain, decay: 115.0, seed: 860 + barIndex * 16 + step)
            }
            // Light kick, rim and conga colour.
            addKick(&out, at: barStart, gain: 0.34, duration: 0.24)
            addKick(&out, at: barStart + beat * 2.0, gain: 0.28, duration: 0.22)
            let rimBeats: [Float] = [1.5, 3.0]
            for (rIndex, rb) in rimBeats.enumerated() {
                let rf = Int(((barStart + rb * beat) * sampleRate).rounded())
                let rc = min(frames(0.06), total - max(rf, 0))
                if rf >= 0 && rf < total && rc > 0 {
                    for i in 0..<rc {
                        let t = seconds(i)
                        let env = expf(-t * 120.0)
                        out[rf + i] += (sinf(twoPi * 1120.0 * t) * 0.55 + noise(i, 880 + barIndex * 3 + rIndex) * 0.45) * env * 0.15
                    }
                }
            }
            let congaTimes: [(Float, Float, Int)] = [(1.0, 190.0, 0), (2.5, 190.0, 1), (3.25, 250.0, 2)]
            for (cIndex, conga) in congaTimes.enumerated() {
                let cf = Int(((barStart + conga.0 * beat) * sampleRate).rounded())
                let cc = min(frames(0.20), total - max(cf, 0))
                if cf >= 0 && cf < total && cc > 0 {
                    var phase: Float = 0.0
                    for i in 0..<cc {
                        let t = seconds(i)
                        let f = conga.1 + 45.0 * expf(-t * 35.0)
                        phase += twoPi * f / sampleRate
                        let env = min(t * 300.0, 1.0) * expf(-t * 22.0)
                        out[cf + i] += sinf(phase) * env * 0.16
                    }
                    _ = cIndex
                }
            }
        }
        // Original breathy flute melody.
        let melody: [(Float, Float, Float)] = [
            (0.0, 1.5, 74.0), (1.5, 0.5, 72.0), (2.0, 1.0, 69.0), (3.0, 1.0, 72.0),
            (4.0, 1.25, 71.0), (5.25, 0.75, 74.0), (6.0, 1.0, 71.0), (7.0, 1.0, 67.0),
            (8.0, 1.5, 76.0), (9.5, 0.5, 74.0), (10.0, 1.0, 71.0), (11.0, 1.0, 67.0),
            (12.0, 1.0, 69.0), (13.0, 0.5, 72.0), (13.5, 0.5, 71.0), (14.0, 1.75, 64.0)
        ]
        for (mIndex, note) in melody.enumerated() {
            addFlute(&out, at: note.0 * beat, duration: note.1 * beat * 0.94, frequency: midi(note.2), gain: 0.16, seed: 900 + mIndex)
        }
        return finish(out, peak: 0.82, edgeFade: 128)
    }
}
