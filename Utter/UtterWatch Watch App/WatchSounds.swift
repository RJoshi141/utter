//
//  WatchSounds.swift
//  UtterWatch Watch App
//
//  utter's own sound set: soft, round "bloops" that match the blob, instead of
//  the system dings. Tones are synthesized once into tiny WAVs held in memory,
//  so there are no audio assets to ship. Each sound pairs with a light tap.
//

import AVFoundation
import WatchKit

enum WatchSound: CaseIterable {
    case tap        // small UI touches: pick a category, toggle
    case listen     // hold starts: the blob opens up
    case release    // hold ends: the blob closes
    case sent       // landed on the phone
    case queued     // waiting for the phone
    case done       // thought marked done
    case toss       // deleted / tossed
    case oops       // something failed
    case ask        // "are you sure?" appears

    /// (start Hz, end Hz, duration s, delay s) per note.
    fileprivate var notes: [(Double, Double, Double, Double)] {
        switch self {
        case .tap:     return [(1400, 1250, 0.025, 0)]
        case .listen:  return [(420, 880, 0.11, 0)]
        case .release: return [(880, 520, 0.10, 0)]
        case .sent:    return [(660, 700, 0.09, 0), (990, 1050, 0.16, 0.08)]
        case .queued:  return [(620, 640, 0.08, 0), (620, 640, 0.08, 0.13)]
        case .done:    return [(700, 760, 0.06, 0), (930, 1000, 0.06, 0.06), (1240, 1320, 0.12, 0.12)]
        case .toss:    return [(420, 160, 0.14, 0)]
        case .oops:    return [(520, 500, 0.09, 0), (390, 370, 0.14, 0.1)]
        case .ask:     return [(360, 420, 0.12, 0)]
        }
    }

    fileprivate var volume: Float {
        switch self {
        case .tap: 0.35
        case .listen, .release: 0.55
        default: 0.6
        }
    }
}

@MainActor
final class WatchSounds {
    static let shared = WatchSounds()

    private var players: [WatchSound: AVAudioPlayer] = [:]

    private init() {
        for sound in WatchSound.allCases {
            if let player = try? AVAudioPlayer(data: Self.render(sound)) {
                player.volume = sound.volume
                player.prepareToPlay()
                players[sound] = player
            }
        }
    }

    /// Plays the sound with a light tap. Safe to call while recording: the
    /// recorder's play-and-record session keeps the speaker available.
    static func play(_ sound: WatchSound) {
        WKInterfaceDevice.current().play(.click)
        shared.playSound(sound)
    }

    private func playSound(_ sound: WatchSound) {
        let session = AVAudioSession.sharedInstance()
        if session.category != .playAndRecord {
            try? session.setCategory(.ambient, options: [.mixWithOthers])
            try? session.setActive(true)
        }
        guard let player = players[sound] else { return }
        player.currentTime = 0
        player.play()
    }

    // MARK: Synthesis

    private static let sampleRate = 44_100.0

    /// A sine "bloop" per note: exponential pitch glide, quick attack, round
    /// decay, plus a soft octave overtone for body.
    nonisolated private static func render(_ sound: WatchSound) -> Data {
        let total = sound.notes.map { $0.2 + $0.3 }.max() ?? 0.1
        let count = Int((total + 0.02) * sampleRate)
        var samples = [Double](repeating: 0, count: count)

        for (f0, f1, duration, delay) in sound.notes {
            let start = Int(delay * sampleRate)
            let length = Int(duration * sampleRate)
            var phase = 0.0
            for i in 0..<length where start + i < count {
                let t = Double(i) / Double(length)
                let freq = f0 * pow(f1 / f0, t)
                phase += 2 * .pi * freq / sampleRate
                let attack = min(1, Double(i) / (0.004 * sampleRate))
                let decay = pow(1 - t, 2.2)
                let tone = sin(phase) + 0.18 * sin(2 * phase)
                samples[start + i] += tone * attack * decay * 0.7
            }
        }
        return wav(samples)
    }

    nonisolated private static func wav(_ samples: [Double]) -> Data {
        var pcm = Data(capacity: samples.count * 2)
        for s in samples {
            var v = Int16(max(-1, min(1, s)) * Double(Int16.max)).littleEndian
            pcm.append(Data(bytes: &v, count: 2))
        }
        func le<T: FixedWidthInteger>(_ v: T) -> Data { withUnsafeBytes(of: v.littleEndian) { Data($0) } }
        var d = Data("RIFF".utf8)
        d += le(UInt32(36 + pcm.count)); d += Data("WAVEfmt ".utf8)
        d += le(UInt32(16)); d += le(UInt16(1)); d += le(UInt16(1))
        d += le(UInt32(sampleRate)); d += le(UInt32(sampleRate * 2))
        d += le(UInt16(2)); d += le(UInt16(16))
        d += Data("data".utf8); d += le(UInt32(pcm.count)); d += pcm
        return d
    }
}
