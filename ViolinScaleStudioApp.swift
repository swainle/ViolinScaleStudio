import SwiftUI
import AVFoundation

@main struct ViolinScaleStudioApp: App {
    var body: some Scene { WindowGroup { PracticeView() } }
}
final class PitchEngine: ObservableObject {
    @Published var frequency: Double = 0
    @Published var running = false
    @Published var error = ""
    private let engine = AVAudioEngine()
    private let worker = DispatchQueue(label: "pitch.analysis")
    private var installed = false
    @Published var starting = false
    private var generation = 0
    func start() {
        guard !running, !starting else { return }
        starting = true
        generation += 1
        let token = generation
        AVAudioSession.sharedInstance().requestRecordPermission { granted in
            DispatchQueue.main.async {
                guard token == self.generation else { return }
                self.starting = false
                guard granted else { self.error = "请在设置中开启麦克风权限"; return }
                do {
                    let session = AVAudioSession.sharedInstance()
                    try session.setCategory(.record, mode: .measurement)
                    try session.setActive(true)
                    let input = self.engine.inputNode
                    let format = input.outputFormat(forBus: 0)
                    guard format.sampleRate > 0, format.channelCount > 0 else { self.stop(); self.error = "无法使用麦克风"; return }
                    input.installTap(onBus: 0, bufferSize: 4096, format: format) { buffer, _ in
                        guard let p = buffer.floatChannelData?[0] else { return }
                        let samples = Array(UnsafeBufferPointer(start: p, count: Int(buffer.frameLength)))
                        self.worker.async {
                            let hz = Self.detect(samples, rate: format.sampleRate)
                            DispatchQueue.main.async { if self.running && self.generation == token { self.frequency = hz } }
                        }
                    }
                    self.installed = true
                    self.engine.prepare(); try self.engine.start(); self.running = true; self.error = ""
                } catch { self.stop(); self.error = error.localizedDescription }
            }
        }
    }
    func stop() {
        generation += 1; starting = false
        engine.stop(); if installed { engine.inputNode.removeTap(onBus: 0); installed = false }
        running = false; frequency = 0
        try? AVAudioSession.sharedInstance().setActive(false)
    }
    static func detect(_ samples: [Float], rate: Double) -> Double {
        let x = stride(from: 0, to: samples.count, by: 2).map { Double(samples[$0]) }
        guard !x.isEmpty, sqrt(x.reduce(0) { $0 + $1*$1 } / Double(x.count)) > 0.003 else { return 0 }
        let sr = rate/2, lo = max(2, Int(sr/3000)), hi = min(Int(sr/170), x.count/2)
        guard hi > lo+2 else { return 0 }
        var d = [Double](repeating: 1, count: hi+1), sum = 0.0
        for t in 1...hi {
            var v = 0.0
            for i in 0..<(x.count-hi) { let a = x[i]-x[i+t]; v += a*a }
            sum += v; d[t] = sum > 0 ? v*Double(t)/sum : 1
        }
        var t = lo
        while t < hi-1 {
            if d[t] < 0.15 {
                while t < hi-1 && d[t+1] < d[t] { t += 1 }
                let a = d[t-1], b = d[t], c = d[t+1], denom = 2*(a-2*b+c)
                return sr/(Double(t)+(abs(denom)>1e-12 ? (a-c)/denom : 0))
            }; t += 1
        }; return 0
    }
}
struct PracticeView: View {
    @StateObject private var mic = PitchEngine()
    @State private var lessonID = "open"
    @State private var session = PracticeSession()
    @State private var tolerance = 25.0
    @State private var a4 = 440.0
    @Environment(\.scenePhase) private var phase
    var lesson: Lesson { Lesson.all.first { $0.id == lessonID } ?? Lesson.all[0] }
    var target: Int? { session.index < lesson.notes.count ? lesson.notes[session.index] : nil }
    var pitch: Double? { mic.frequency > 0 ? 69 + 12*log2(mic.frequency/a4) : nil }
    var delta: Double? { guard let pitch, let target else { return nil }; return (pitch-Double(target))*100 }
    var feedback: String {
        guard target != nil else { return "完成！" }
        guard let delta else { return "拉出目标音，保持稳定" }
        if abs(delta) > 50 { return "音符不正确，请参考弦线和指法" }
        if abs(delta) <= tolerance { return "音准良好，请保持！" }
        return delta < 0 ? "偏低：手指稍向琴桥移动" : "偏高：手指稍向琴头移动"
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Picker("课程", selection: $lessonID) { ForEach(Lesson.all) { Text($0.title).tag($0.id) } }.pickerStyle(.menu)
                    Picker("音准要求", selection: $tolerance) { Text("入门 ±25").tag(25.0); Text("进阶 ±15").tag(15.0) }.pickerStyle(.segmented)
                    Stepper("A4 = \(Int(a4)) Hz", value: $a4, in: 415...466)
                    ProgressView(value: Double(session.index), total: Double(lesson.notes.count))
                    Text("\(session.index) / \(lesson.notes.count)").monospacedDigit()
                    if let target {
                        Text("下一个音").foregroundStyle(.secondary)
                        Text(Lesson.name(target)).font(.system(size: 72, weight: .bold, design: .rounded))
                        Text(Lesson.fingering(target)).font(.title2.bold())
                        Text("识别：\(pitch.map { Lesson.name(Int($0.rounded())) } ?? "—")")
                        GeometryReader { g in
                            ZStack { Capsule().fill(.gray.opacity(0.2)); Capsule().fill(.green.opacity(0.25)).frame(width: g.size.width * CGFloat(tolerance/50)); if let delta { Circle().fill(abs(delta) <= tolerance ? Color.green : Color.orange).frame(width: 22,height: 22).offset(x: CGFloat(max(-50,min(50,delta))/100)*(g.size.width-22)) } }
                        }.frame(height: 24)
                        HStack { Text("偏低"); Spacer(); Text("准确"); Spacer(); Text("偏高") }.font(.caption)
                        Text(feedback).font(.headline).multilineTextAlignment(.center)
                    } else {
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 64)).foregroundStyle(.green)
                        Text("完成练习！").font(.largeTitle.bold())
                        Text(String(format: "已通过音符平均偏差 %.1f cents", session.errors.reduce(0,+)/Double(max(1,session.errors.count))))
                    }
                    Button(mic.running ? "停止收音" : mic.starting ? "连接麦克风…" : "开始练习") { if mic.running { mic.stop(); session.stableSince=nil; session.samples=[] } else { if target == nil { reset() }; mic.start() } }.buttonStyle(.borderedProminent).controlSize(.large).disabled(mic.starting)
                    Button("重新练习", action: reset).buttonStyle(.bordered)
                    if !mic.error.isEmpty { Text(mic.error).foregroundStyle(.red) }
                }.padding(24).frame(maxWidth: 600)
            }.frame(maxWidth: .infinity).navigationTitle("小提琴音阶教练")
        }.onChange(of: lessonID) { _ in reset() }.onChange(of: tolerance) { _ in reset() }.onChange(of: a4) { _ in reset() }
        .onReceive(mic.$frequency) { hz in
            guard mic.running, let target else { return }
            if session.consume(hz: hz, target: target, now: ProcessInfo.processInfo.systemUptime, tolerance: tolerance, a4: a4), session.index == lesson.notes.count { mic.stop() }
        }.onChange(of: phase) { value in if value != .active { mic.stop(); session.stableSince=nil; session.samples=[] } }.onDisappear { mic.stop() }
    }
    func reset() { session = PracticeSession() }
}
