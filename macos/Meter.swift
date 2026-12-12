import Foundation

struct Counters {
    let rx: UInt64
    let tx: UInt64
}

func readCounters() -> [String: Counters]? {
    var rows = [NFRow](repeating: NFRow(), count: 256)
    let count = nf_read(&rows, 256)
    if count < 0 { return nil }
    var result: [String: Counters] = [:]
    for row in rows.prefix(Int(count)) {
        let name = withUnsafeBytes(of: row.name) { String(decoding: $0.prefix(while: { $0 != 0 }), as: UTF8.self) }
        result[name] = Counters(rx: row.received, tx: row.sent)
    }
    return result
}

final class Meter {
    var selected = ""
    var bits = false
    var interfaces: [String] = []
    var previous: [String: Counters] = [:]
    var last: Double?
    var start: Double?
    var totals = [0.0, 0.0]
    var rates = [0.0, 0.0]
    var ready = false
    var label = "等待采样"
    var history: [[Double]] = []

    func reset() {
        previous.removeAll()
        history.removeAll()
        last = nil
        start = nil
        ready = false
        totals = [0, 0]
        rates = [0, 0]
    }
    func update(_ sample: [String: Counters]?, at time: Double) {
        if start == nil { start = time }
        let all = sample ?? [:]
        interfaces = all.keys.sorted()
        let current = all.filter { item in
            if !selected.isEmpty { return item.key == selected }
            return item.key.range(of: "^en[0-9]+$", options: .regularExpression) != nil
        }
        let names = current.keys.sorted()
        label = sample == nil ? "读取失败" : names.isEmpty ? "未连接" :
            names.count == 1 ? names[0] : "自动 · \(names.count) 个接口"
        let dt = time - (last ?? time)
        var delta = [0.0, 0.0]
        ready = false
        for (id, c) in current {
            guard let old = previous[id], dt > 0 else { continue }
            if c.rx >= old.rx { delta[0] += Double(c.rx - old.rx) }
            if c.tx >= old.tx { delta[1] += Double(c.tx - old.tx) }
            ready = true
        }
        if dt > 5 { ready = false; history.removeAll() }
        for i in 0...1 {
            totals[i] += delta[i]
            rates[i] = ready ? delta[i] / dt : 0
        }
        previous = current
        last = time
        history.append(rates)
        if history.count > 60 { history.removeFirst() }
    }
    func format(_ bytes: Double, rate: Bool = true) -> String {
        let bit = bits && rate
        var value = bytes * (bit ? 8 : 1)
        let units = bit ? ["bps","Kbps","Mbps","Gbps","Tbps","Pbps"] : ["B","KB","MB","GB","TB","PB"]
        var i = 0
        while value >= 999.5 && i < units.count - 1 { value /= 1000; i += 1 }
        let fmt = i == 0 || value >= 99.95 ? "%.0f" : value >= 9.995 ? "%.1f" : "%.2f"
        return String(format: fmt, value) + " " + units[i] + (rate && !bit ? "/s" : "")
    }
}

func selfTest() {
    let m = Meter()
    func demo(_ n: UInt64) -> [String: Counters] {
        ["en0": Counters(rx: n, tx: 2*n), "utun2": Counters(rx: 3*n, tx: 4*n)]
    }
    m.update(demo(100), at: 0)
    precondition(!m.ready && m.totals == [0,0])
    m.update(demo(3100), at: 1.5)
    precondition(m.rates == [2000,4000])
    m.update(demo(0), at: 2.5)
    precondition(m.totals == [3000,6000])
    m.update(nil, at: 3.5)
    m.update(demo(9999), at: 4.5)
    precondition(!m.ready && m.totals == [3000,6000])
    m.reset()
    m.selected = "utun2"
    for i in 0...70 { m.update(demo(UInt64(i)), at: Double(i)) }
    precondition(m.history.count == 60 && m.rates == [3,4])
    m.bits = true
    precondition(m.format(125000) == "1.00 Mbps")
    precondition(readCounters()?.isEmpty == false)
    print("PASS: counters, filtering, timing, units, history, reset and reconnect")
}
