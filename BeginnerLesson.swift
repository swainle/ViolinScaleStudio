import Foundation
struct Lesson: Identifiable {
    let id: String
    let title: String
    let notes: [Int]
    static let all = [
        Lesson(id: "open", title: "四条空弦", notes: [55,62,69,76]),
        scale("g", "G 大调", 55), scale("d", "D 大调", 62), scale("a", "A 大调", 69)
    ]
    static func scale(_ id: String, _ title: String, _ root: Int) -> Lesson {
        let up = [0,2,4,5,7,9,11,12].map { root + $0 }
        return Lesson(id: id, title: title, notes: up + Array(up.dropLast().reversed()))
    }
    static func name(_ n: Int) -> String {
        ["C","C♯","D","D♯","E","F","F♯","G","G♯","A","A♯","B"][((n % 12)+12)%12] + String(n/12-1)
    }
    static func fingering(_ n: Int) -> String {
        let base = [76,69,62,55].first { $0 <= n } ?? 55
        let finger = [0:"0 空弦",1:"低 1 指",2:"1 指",3:"低 2 指",4:"高 2 指",5:"3 指",6:"高 3 指",7:"4 指"][n-base] ?? "—"
        return "\(name(base).dropLast()) 弦 · \(finger)"
    }
}
struct PracticeSession {
    var index = 0
    var errors: [Double] = []
    var stableSince: Double? = nil
    var samples: [Double] = []
    mutating func consume(hz: Double, target: Int, now: Double, tolerance: Double, a4: Double = 440) -> Bool {
        let delta = hz > 0 ? (69 + 12 * log2(hz/a4) - Double(target))*100 : Double.infinity
        guard delta.isFinite, abs(delta) <= tolerance else { stableSince = nil; samples = []; return false }
        if stableSince == nil { stableSince = now }
        samples.append(abs(delta))
        guard now - (stableSince ?? now) >= 0.30, samples.count >= 3 else { return false }
        errors.append(samples.reduce(0,+)/Double(samples.count)); index += 1; stableSince = nil; samples = []; return true
    }
}