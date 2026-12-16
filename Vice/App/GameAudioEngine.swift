import Foundation
import AVFoundation
import AudioToolbox
import UIKit
import QuartzCore

/// M8 audio engine. Owns one AVAudioEngine graph built once:
/// 10 fixed one-shot voices + 13 loop voices, 4 varispeed units, and one soft limiter.
/// Every buffer is generated on device by AudioSynth; nothing is loaded from the network.
final class GameAudioEngine {
    private let engine = AVAudioEngine()
    private let sfxMixer = AVAudioMixerNode()
    private let musicMixer = AVAudioMixerNode()
    private let sumMixer = AVAudioMixerNode()
    private let limiter: AVAudioUnitEffect = {
        var description = AudioComponentDescription()
        description.componentType = kAudioUnitType_Effect
        description.componentSubType = kAudioUnitSubType_DynamicsProcessor
        description.componentManufacturer = kAudioUnitManufacturer_Apple
        description.componentFlags = 0
        description.componentFlagsMask = 0
        return AVAudioUnitEffect(audioComponentDescription: description)
    }()
    private var monoFormat: AVAudioFormat?
    private var graphReady = false

    private let bank = SynthesizedAudioBank()
    private var buffers: [AVAudioPCMBuffer?] = []
    private var oneShotNodes: [AVAudioPlayerNode] = []
    private var loopPlayers: [AVAudioPlayerNode] = []
    private var loopVarispeeds: [AVAudioUnitVarispeed?] = []
    private var loopVolumes: [Float] = []
    private var loopTargets: [Float] = []
    private var loopScheduled: [Bool] = []
    private var radioBuffers: [AVAudioPCMBuffer?] = [nil, nil, nil]
    private var radioBufferLoading = false
    private var radioScheduledStation = -1

    private var settings = AudioSettings()
    private var radio = RadioController()
    private var drivetrain = VehicleDrivetrain()
    private var voicePool = AudioVoicePool()
    private var hapticGenerator: UIImpactFeedbackGenerator?

    private var pausedByUI = false
    private var isInterrupted = false
    private var appSuspended = false
    private var needsLoopReschedule = true
    private var lastStartAttempt: CFTimeInterval = 0
    private var lastUpdateTime: CFTimeInterval = 0
    private var footstepTimer: Float = 0.0
    private var footstepIndex: Int = 0
    private var lastHandbrake = false
    private var observerTokens: [NSObjectProtocol] = []

    // MARK: Setup

    init() {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: Double(AudioSynth.sampleRate), channels: 1) else {
            return
        }
        monoFormat = format
        setupGraph(format: format)
        buildStaticBuffers(format: format)
        hapticGenerator = UIImpactFeedbackGenerator(style: .light)
        hapticGenerator?.prepare()
        graphReady = true
        installObservers()
        preloadRadioBuffers()
    }

    deinit {
        for token in observerTokens {
            NotificationCenter.default.removeObserver(token)
        }
        observerTokens.removeAll()
        if graphReady {
            engine.stop()
        }
    }

    private func setupGraph(format: AVAudioFormat) {
        engine.attach(sfxMixer)
        engine.attach(musicMixer)
        engine.attach(sumMixer)
        engine.attach(limiter)

        // Soft limiter before the main mixer. Conservative internal gains keep normal
        // playback well below the knee; peaks never pass 0 dBFS.
        if let tree = limiter.auAudioUnit.parameterTree {
            let settings: [(AudioUnitParameterID, Float)] = [
                (kDynamicsProcessorParam_Threshold, -3.0),
                (kDynamicsProcessorParam_HeadRoom, 2.0),
                (kDynamicsProcessorParam_AttackTime, 0.003),
                (kDynamicsProcessorParam_ReleaseTime, 0.12),
                (kDynamicsProcessorParam_OverallGain, 0.0)
            ]
            for (address, value) in settings {
                tree.parameter(withAddress: AUParameterAddress(address))?.value = value
            }
        }

        engine.connect(sfxMixer, to: sumMixer, format: format)
        engine.connect(musicMixer, to: sumMixer, format: format)
        engine.connect(sumMixer, to: limiter, format: format)
        engine.connect(limiter, to: engine.mainMixerNode, format: format)

        oneShotNodes.reserveCapacity(AudioVoicePool.maxVoices)
        for _ in 0..<AudioVoicePool.maxVoices {
            let node = AVAudioPlayerNode()
            engine.attach(node)
            engine.connect(node, to: sfxMixer, format: format)
            node.volume = 0.0
            oneShotNodes.append(node)
        }

        let loopCount = AudioLoop.allCases.count
        loopPlayers.reserveCapacity(loopCount)
        loopVarispeeds.reserveCapacity(loopCount)
        for loop in AudioLoop.allCases {
            let node = AVAudioPlayerNode()
            engine.attach(node)
            let targetMixer = loop.usesMusicMixer ? musicMixer : sfxMixer
            if loop.usesVarispeed {
                let vari = AVAudioUnitVarispeed()
                engine.attach(vari)
                vari.rate = 1.0
                engine.connect(node, to: vari, format: format)
                engine.connect(vari, to: targetMixer, format: format)
                loopVarispeeds.append(vari)
            } else {
                engine.connect(node, to: targetMixer, format: format)
                loopVarispeeds.append(nil)
            }
            node.volume = 0.0
            loopPlayers.append(node)
        }
        loopVolumes = Array(repeating: 0.0, count: loopCount)
        loopTargets = Array(repeating: 0.0, count: loopCount)
        loopScheduled = Array(repeating: false, count: loopCount)
    }

    private static func makePCMBuffer(_ samples: [Float], format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard !samples.isEmpty,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)) else {
            return nil
        }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        guard let channel = buffer.floatChannelData?[0] else { return nil }
        samples.withUnsafeBufferPointer { pointer in
            if let base = pointer.baseAddress {
                channel.update(from: base, count: samples.count)
            }
        }
        return buffer
    }

    private func buildStaticBuffers(format: AVAudioFormat) {
        let total = AudioBufferKind.allCases.count
        buffers = Array(repeating: nil, count: total)
        for kind in AudioBufferKind.allCases where !kind.isMusic {
            let samples = bank.sample(for: kind)
            buffers[kind.rawValue] = GameAudioEngine.makePCMBuffer(samples, format: format)
        }
    }

    private func preloadRadioBuffers() {
        guard !radioBufferLoading, let format = monoFormat else { return }
        radioBufferLoading = true
        DispatchQueue.global(qos: .utility).async { [weak self] in
            var generated: [AVAudioPCMBuffer?] = [nil, nil, nil]
            for style in RadioStationStyle.allCases {
                let samples = AudioSynth.make(AudioBufferKind.music(for: style))
                generated[style.rawValue] = GameAudioEngine.makePCMBuffer(samples, format: format)
            }
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.radioBuffers = generated
                self.radioBufferLoading = false
            }
        }
    }

    private func installObservers() {
        let center = NotificationCenter.default
        observerTokens.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            self?.processInterruption(note)
        })
        observerTokens.append(center.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            self?.processRouteChange(note)
        })
        observerTokens.append(center.addObserver(
            forName: UIApplication.willResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handleWillResignActive()
        })
        observerTokens.append(center.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handleDidBecomeActive()
        })
    }

    // MARK: Session and interruptions

    private func processInterruption(_ note: Notification) {
        guard graphReady else { return }
        guard let rawType = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: rawType) else { return }
        if type == .began {
            // Phone call or another app takes the session: cut gameplay audio at once.
            isInterrupted = true
            needsLoopReschedule = true
            pauseAllLoopPlayersLocked()
            stopRadioLocked()
            if engine.isRunning { engine.stop() }
        } else if type == .ended {
            isInterrupted = false
            needsLoopReschedule = true
            if !settings.muted && !appSuspended {
                startEngineLocked(force: true)
            }
        }
    }

    private func processRouteChange(_ note: Notification) {
        guard graphReady else { return }
        guard let rawReason = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: rawReason) else { return }
        if reason == .oldDeviceUnavailable {
            // Headphones or car audio unplugged: restart cleanly on the new route.
            needsLoopReschedule = true
            pauseAllLoopPlayersLocked()
            stopRadioLocked()
            if engine.isRunning { engine.stop() }
            if !settings.muted && !isInterrupted && !appSuspended {
                startEngineLocked(force: true)
            }
        }
    }

    private func handleWillResignActive() {
        guard graphReady else { return }
        appSuspended = true
        needsLoopReschedule = true
        pauseAllLoopPlayersLocked()
        stopRadioLocked()
        if engine.isRunning { engine.stop() }
        lastUpdateTime = 0
    }

    private func handleDidBecomeActive() {
        guard graphReady else { return }
        appSuspended = false
        lastUpdateTime = 0
        if !settings.muted && !isInterrupted {
            startEngineLocked(force: true)
        }
    }

    private func startEngineLocked(force: Bool = false) {
        guard graphReady, !settings.muted, !isInterrupted, !appSuspended else { return }
        let now = CACurrentMediaTime()
        if !force && !engine.isRunning && now - lastStartAttempt < 0.4 { return }
        lastStartAttempt = now
        do {
            let session = AVAudioSession.sharedInstance()
            // Ambient respects the ring/silent switch and mixes politely with other audio.
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            if needsLoopReschedule || !engine.isRunning {
                if engine.isRunning { engine.stop() }
                needsLoopReschedule = true
                try engine.start()
            }
            if needsLoopReschedule {
                rescheduleGameplayLoopsLocked()
                needsLoopReschedule = false
            }
            if pausedByUI {
                pauseAllLoopPlayersLocked()
            } else {
                resumeGameplayLoopsLocked()
            }
        } catch {
            needsLoopReschedule = true
        }
    }

    private func rescheduleGameplayLoopsLocked() {
        for node in oneShotNodes {
            node.stop()
        }
        voicePool.stopAll()
        let radioIndex = AudioLoop.radio.rawValue
        for index in loopPlayers.indices {
            let node = loopPlayers[index]
            node.stop()
            node.volume = 0.0
            loopVolumes[index] = 0.0
            loopScheduled[index] = false
            guard index != radioIndex,
                  let loop = AudioLoop(rawValue: index),
                  let buffer = buffers[loop.bufferKind.rawValue] else { continue }
            node.scheduleBuffer(buffer, at: nil, options: [.loops], completionHandler: nil)
            loopScheduled[index] = true
            if !pausedByUI {
                node.play()
            }
        }
        radioScheduledStation = -1
    }

    private func pauseAllLoopPlayersLocked() {
        for node in loopPlayers where node.isPlaying {
            node.pause()
        }
    }

    private func resumeGameplayLoopsLocked() {
        guard engine.isRunning else { return }
        let radioIndex = AudioLoop.radio.rawValue
        for index in loopPlayers.indices where index != radioIndex {
            if loopScheduled[index] && !loopPlayers[index].isPlaying {
                loopPlayers[index].play()
            }
        }
    }

    private func stopRadioLocked() {
        let radioIndex = AudioLoop.radio.rawValue
        guard radioIndex >= 0, radioIndex < loopPlayers.count else { return }
        let node = loopPlayers[radioIndex]
        node.stop()
        node.volume = 0.0
        loopScheduled[radioIndex] = false
        loopVolumes[radioIndex] = 0.0
        loopTargets[radioIndex] = 0.0
        radioScheduledStation = -1
    }

    private func scheduleRadioLocked() {
        let radioIndex = AudioLoop.radio.rawValue
        guard graphReady, engine.isRunning, !pausedByUI, !settings.muted,
              radioIndex >= 0, radioIndex < loopPlayers.count,
              let styleBuffer = radioBuffers[radio.station.style.rawValue] else { return }
        let node = loopPlayers[radioIndex]
        node.stop()
        node.volume = loopVolumes[radioIndex]
        node.scheduleBuffer(styleBuffer, at: nil, options: [.loops], completionHandler: nil)
        loopScheduled[radioIndex] = true
        radioScheduledStation = radio.stationIndex
        node.play()
    }

    // MARK: Public control

    func apply(settings newSettings: AudioSettings) {
        let clean = newSettings.clamped()
        guard graphReady else {
            settings = clean
            return
        }
        let previousStation = radio.stationIndex
        let wasMuted = settings.muted
        settings = clean
        radio.setStationIndex(clean.stationIndex)
        if radio.stationIndex != previousStation {
            stopRadioLocked()
        }
        let gains = AudioMath.groupGains(master: clean.master, music: clean.music, sfx: clean.sfx, muted: clean.muted)
        engine.mainMixerNode.outputVolume = gains.master
        musicMixer.outputVolume = gains.music
        sfxMixer.outputVolume = gains.sfx
        if clean.muted {
            if !wasMuted || engine.isRunning {
                pauseAllLoopPlayersLocked()
                stopRadioLocked()
                if engine.isRunning { engine.stop() }
                let session = AVAudioSession.sharedInstance()
                try? session.setActive(false, options: [.notifyOthersOnDeactivation])
            }
            needsLoopReschedule = true
            return
        }
        if !engine.isRunning || needsLoopReschedule {
            startEngineLocked(force: true)
        } else if !pausedByUI {
            resumeGameplayLoopsLocked()
        }
    }

    /// Pause gameplay audio while the phone menu or a shop panel is open. UI taps still play.
    func setPaused(_ paused: Bool) {
        guard graphReady else { return }
        if paused == pausedByUI { return }
        pausedByUI = paused
        lastUpdateTime = 0
        footstepTimer = 0.0
        if paused {
            pauseAllLoopPlayersLocked()
        } else if !settings.muted && !isInterrupted && !appSuspended {
            if !engine.isRunning || needsLoopReschedule {
                startEngineLocked(force: true)
            } else {
                resumeGameplayLoopsLocked()
            }
        }
    }

    /// Immediate cue for UI actions called outside the draw loop (phone open, tab taps, close).
    func playCue(_ cue: AudioCue) {
        guard graphReady else { return }
        if !appSuspended {
            triggerHapticLocked(for: cue)
        }
        guard !settings.muted, !isInterrupted, !appSuspended else { return }
        if !engine.isRunning {
            startEngineLocked()
        }
        guard engine.isRunning else { return }
        playOneShotLocked(for: cue)
    }

    func silentCue(_ cue: AudioCue) {
        guard graphReady else { return }
        if !appSuspended {
            triggerHapticLocked(for: cue)
        }
    }

    // MARK: Frame update

    func update(snapshot: AudioFrameSnapshot, cues: [AudioCue]) {
        guard graphReady else { return }
        let now = CACurrentMediaTime()
        var dt: Float = 0.0
        if lastUpdateTime > 0.0 {
            let elapsed = now - lastUpdateTime
            dt = Float(min(max(elapsed, 0.0), 0.1))
        }
        lastUpdateTime = now

        if !cues.isEmpty {
            for cue in cues {
                playCue(cue)
            }
        }

        voicePool.update(deltaTime: dt)

        guard !pausedByUI else {
            lastHandbrake = false
            return
        }
        guard !settings.muted, !isInterrupted, !appSuspended else { return }
        if !engine.isRunning {
            startEngineLocked()
        }
        guard engine.isRunning else { return }

        updateFootstepsLocked(snapshot: snapshot, dt: dt)
        updateLoopsLocked(snapshot: snapshot, dt: dt)
    }

    private func triggerHapticLocked(for cue: AudioCue) {
        guard settings.hapticsEnabled else { return }
        let strength = AudioMath.haptic(for: cue)
        guard case .light(let intensity) = strength else { return }
        if hapticGenerator == nil {
            hapticGenerator = UIImpactFeedbackGenerator(style: .light)
        }
        let clamped = AudioMath.clamp(intensity, 0.2, 1.0)
        hapticGenerator?.impactOccurred(intensity: CGFloat(clamped))
        hapticGenerator?.prepare()
    }

    private func playOneShotLocked(for cue: AudioCue) {
        guard let (effect, scale) = cue.oneShot() else { return }
        playSoundLocked(effect, gainScale: scale)
        // M13: gunshots carry a short distance tail layer.
        if effect == .gunshotPistol || effect == .gunshotShotgun || effect == .policeShot {
            playSoundLocked(.gunshotTail, gainScale: 0.45)
        }
    }

    private func playSoundLocked(_ effect: SoundEffect, gainScale: Float) {
        let kind = effect.bufferKind
        let bufferIndex = kind.rawValue
        guard bufferIndex >= 0, bufferIndex < buffers.count, let buffer = buffers[bufferIndex] else { return }
        let slot = voicePool.allocate(effect, duration: effect.duration, priority: effect.priority)
        guard slot >= 0, slot < oneShotNodes.count else { return }
        let node = oneShotNodes[slot]
        node.stop()
        let volume = AudioMath.clamp(effect.gain * gainScale, 0.0, 1.0)
        node.volume = volume
        node.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
        node.play()
    }

    private func updateFootstepsLocked(snapshot: AudioFrameSnapshot, dt: Float) {
        footstepTimer -= dt
        let moving = !snapshot.inCar && snapshot.grounded && snapshot.speedMps > AudioMath.walkThreshold
        guard moving else {
            if snapshot.speedMps <= AudioMath.walkThreshold {
                footstepTimer = 0.0
            } else {
                footstepTimer = min(footstepTimer, 0.05)
            }
            return
        }
        if footstepTimer <= 0.0 {
            let surface = snapshot.footSurface
            let variant = AudioMath.footstepVariant(stepIndex: footstepIndex, surface: surface)
            let gain = AudioMath.footstepGain(
                speed: snapshot.speedMps,
                sprinting: snapshot.isSprinting,
                surface: surface
            )
            playSoundLocked(.footstep(surface: surface, variant: variant), gainScale: gain)
            footstepIndex &+= 1
            let cadence = AudioMath.footstepCadence(speed: snapshot.speedMps, sprinting: snapshot.isSprinting)
            footstepTimer = cadence > 0.1 ? 1.0 / cadence : 0.35
        }
    }

    private func updateLoopsLocked(snapshot: AudioFrameSnapshot, dt: Float) {
        let loopCount = loopPlayers.count
        guard loopCount == AudioLoop.allCases.count else { return }
        for index in loopTargets.indices {
            loopTargets[index] = 0.0
        }

        let inCar = snapshot.inCar
        let speedMps = snapshot.speedMps.isFinite ? abs(snapshot.speedMps) : 0.0
        let throttle = AudioMath.clamp01(snapshot.throttle)
        let output = drivetrain.update(
            deltaTime: dt,
            speedKmh: snapshot.speedKmh,
            throttle: throttle,
            inCar: inCar
        )

        // Car loops: one engine loop per engine class. A stalled engine is
        // silent; misfires lower the engine volume. Class rates shape the V8
        // rumble and the motorcycle rev on top of the shared drivetrain RPM.
        let activeClass: EngineClass = inCar ? snapshot.engineClass : .fourCylinder
        let engineRunning = inCar && snapshot.engineRunning
        let stallDuck = 1.0 - 0.35 * AudioMath.clamp01(snapshot.misfire)
        let engineVolume = engineRunning ? output.volume * max(stallDuck, 0.2) : 0.0
        loopTargets[AudioLoop.engine.rawValue] = activeClass == .fourCylinder ? engineVolume : 0.0
        loopTargets[AudioLoop.engineV8.rawValue] = activeClass == .v8 ? engineVolume : 0.0
        loopTargets[AudioLoop.engineMotorcycle.rawValue] = activeClass == .motorcycle ? engineVolume : 0.0
        let squeal = inCar
            ? AudioMath.tireSquealIntensity(speed: speedMps, steering: snapshot.steering, throttle: throttle, handbrake: snapshot.handbrake)
            : 0.0
        loopTargets[AudioLoop.tyreSqueal.rawValue] = squeal * 0.50
        loopTargets[AudioLoop.brakeHiss.rawValue] = inCar
            ? AudioMath.brakeHissGain(speed: speedMps, braking: snapshot.braking, handbrake: snapshot.handbrake)
            : 0.0
        loopTargets[AudioLoop.horn.rawValue] = (inCar && snapshot.horn) ? 0.42 : 0.0

        // Air, surf and city beds. Inside an interior each room has its own
        // mix profile and the street beds are pulled down.
        let interiorLevel = AudioMath.clamp01(snapshot.interiorLevel)
        let interiorProfile = InteriorSoundProfile(rawValue: snapshot.interiorAmbienceRaw)
        let interiorMix = interiorProfile?.mix
        let streetGain = 1.0 - interiorLevel
        loopTargets[AudioLoop.wind.rawValue] = AudioMath.windGain(speedMps: inCar ? speedMps : snapshot.speedMps, inCar: inCar) * streetGain
            + (interiorMix?.wind ?? 0.0) * interiorLevel
        loopTargets[AudioLoop.surf.rawValue] = AudioMath.beachGain(z: snapshot.z) * streetGain
            + (interiorMix?.surf ?? 0.0) * interiorLevel
        loopTargets[AudioLoop.cityBed.rawValue] = 0.14 * streetGain
            + (interiorMix?.cityBed ?? 0.0) * interiorLevel
        loopTargets[AudioLoop.trafficNear.rawValue] = AudioMath.nearbyGain(count: snapshot.nearbyTrafficCount, cap: 8) * 0.42 * streetGain
            + (interiorMix?.traffic ?? 0.0) * interiorLevel
        loopTargets[AudioLoop.crowdNear.rawValue] = AudioMath.nearbyGain(count: snapshot.nearbyPedestrianCount, cap: 14) * 0.34 * streetGain
            + (interiorMix?.crowd ?? 0.0) * interiorLevel

        // Police sirens and the chopper are muffled while inside a room.
        let sirenDuck = 1.0 - interiorLevel * (1.0 - (interiorMix?.siren ?? 0.4))
        loopTargets[AudioLoop.sirenNear.rawValue] = AudioMath.sirenGain(
            distance: snapshot.nearestPoliceDistance,
            unitCount: snapshot.policeUnitCount
        ) * sirenDuck
        loopTargets[AudioLoop.sirenFar.rawValue] = AudioMath.sirenBackupGain(
            distance: snapshot.nearestPoliceDistance,
            unitCount: snapshot.policeUnitCount
        ) * sirenDuck
        loopTargets[AudioLoop.helicopter.rawValue] = AudioMath.heliGain(
            distance: snapshot.helicopterDistance,
            active: snapshot.helicopterActive
        ) * sirenDuck

        // Radio: starts in the car, fades on foot, ducks under briefs and wanted heat.
        radio.setInCar(inCar)
        let radioIndex = AudioLoop.radio.rawValue
        let radioMix = AudioMath.radioMix(
            inCar: inCar,
            speedKmh: snapshot.speedKmh,
            missionBrief: snapshot.missionBriefActive,
            phoneCall: snapshot.phoneCallActive,
            wantedStars: snapshot.wantedStars,
            stationIndex: radio.stationIndex,
            musicVolume: 1.0
        )
        let radioWanted = inCar && settings.music > 0.001
        if radioWanted {
            let styleIndex = radio.station.style.rawValue
            if styleIndex >= 0, styleIndex < radioBuffers.count, radioBuffers[styleIndex] != nil {
                if radioScheduledStation != radio.stationIndex || !loopScheduled[radioIndex] {
                    scheduleRadioLocked()
                }
                if loopScheduled[radioIndex] {
                    loopTargets[radioIndex] = radioMix.gain
                    let node = loopPlayers[radioIndex]
                    if !node.isPlaying {
                        node.play()
                    }
                }
            }
        } else if loopScheduled[radioIndex] && !loopPlayers[radioIndex].isPlaying {
            // Returning from the phone while on foot: do not resume the radio.
            stopRadioLocked()
        }

        // Smooth every loop volume with one bounded pass.
        for index in 0..<loopCount {
            guard let loop = AudioLoop(rawValue: index) else { continue }
            let target = AudioMath.clamp01(loopTargets[index])
            let rate = GameAudioEngine.smoothingRate(for: loop)
            let value = AudioMath.approach(current: loopVolumes[index], target: target, deltaTime: dt, rate: rate)
            loopVolumes[index] = value
            loopPlayers[index].volume = value
        }

        if loopScheduled[radioIndex] && loopTargets[radioIndex] <= 0.0001 && loopVolumes[radioIndex] <= 0.015 {
            stopRadioLocked()
        }

        // Pitch / varispeed (6 fixed units).
        if let engineVarispeed = loopVarispeeds[AudioLoop.engine.rawValue] {
            engineVarispeed.rate = AudioMath.clamp(output.rate, 0.55, 2.30)
        }
        if let v8Varispeed = loopVarispeeds[AudioLoop.engineV8.rawValue] {
            v8Varispeed.rate = AudioMath.clamp(output.rate * EngineClass.v8.audioRateScale, 0.55, 2.30)
        }
        if let bikeVarispeed = loopVarispeeds[AudioLoop.engineMotorcycle.rawValue] {
            bikeVarispeed.rate = AudioMath.clamp(output.rate * EngineClass.motorcycle.audioRateScale, 0.70, 2.60)
        }
        let sirenRate = AudioMath.sirenRate(unitCount: snapshot.policeUnitCount, distance: snapshot.nearestPoliceDistance)
        if let nearVarispeed = loopVarispeeds[AudioLoop.sirenNear.rawValue] {
            nearVarispeed.rate = sirenRate
        }
        if let farVarispeed = loopVarispeeds[AudioLoop.sirenFar.rawValue] {
            farVarispeed.rate = AudioMath.clamp(sirenRate * 0.985 + 0.012, 0.90, 1.08)
        }
        if let heliVarispeed = loopVarispeeds[AudioLoop.helicopter.rawValue] {
            heliVarispeed.rate = AudioMath.heliDopplerRate(
                radialVelocity: snapshot.helicopterRadialVelocity,
                overhead: snapshot.helicopterOverhead
            )
        }

        // Handbrake pull: one short mechanical chirp on the rising edge.
        if inCar && snapshot.handbrake && !lastHandbrake {
            playSoundLocked(.handbrake, gainScale: 1.0)
        }
        lastHandbrake = snapshot.handbrake
    }

    private static func smoothingRate(for loop: AudioLoop) -> Float {
        switch loop {
        case .engine: return 6.0
        case .engineV8: return 6.0
        case .engineMotorcycle: return 7.0
        case .tyreSqueal: return 12.0
        case .brakeHiss: return 14.0
        case .wind: return 2.8
        case .surf: return 1.8
        case .cityBed: return 1.5
        case .trafficNear: return 2.2
        case .crowdNear: return 2.0
        case .sirenNear, .sirenFar: return 4.5
        case .helicopter: return 4.0
        case .horn: return 24.0
        case .radio: return 7.0
        }
    }
}
