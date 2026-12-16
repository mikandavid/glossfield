import AppKit

func verify(_ result: Bool, _ what: String) {
    if !result { fatalError("Failed: " + what) }
}
let gib = UInt64(1 << 30)
func reading(_ cpu: Double?, _ gb: Double, _ prior: AppUsage? = nil) -> AppUsage {
    return AppUsage(cpu: cpu, bytes: UInt64(gb * Double(gib)), memory: 24 * gib, previous: prior)
}
let idle = reading(0, 0.2)
verify(idle.activity == .quiet && !idle.large, "idle")
let spike = reading(172, 2.4, idle)
verify(spike.activity == .working && !spike.large, "one short spike")
let warm = reading(41, 3, spike)
verify(warm.activity == .warm && warm.large, "two warm samples")
let hot = reading(101, 9, spike)
verify(hot.activity == .hot && hot.large, "two hot samples")
let hold = reading(77, 2.8, hot)
verify(hold.activity == .hot && hold.large, "hysteresis")
verify(reading(4, 2.5, hold).activity == .quiet && !reading(4, 2.5, hold).large, "return to normal")
verify(reading(nil, 0.75).cpuText == "…" && reading(1, 0.75).memoryText == "768 MB", "baseline formatting")
verify(
    reading(312, 5.25).cpuText == "312%" && reading(0.1, 1.5).memoryText == "1.5 GB", "multicore formatting")
let child = Process()
child.executableURL = URL(fileURLWithPath: "/bin/sleep")
child.arguments = ["5"]
try child.run()
defer { if child.isRunning { child.terminate() } }
let r = UsageReader()
let first = r.sample([getpid(): "root"])
verify(first["root"]!.processCount >= 2 && first["root"]!.cpu == nil, "descendant collection")
let split = r.sample([getpid(): "root", child.processIdentifier: "other"])
verify(
    split["other"]?.processCount == 1 && split["root"]!.processCount == first["root"]!.processCount - 1,
    "no double counting")
let selfUsage = r.sample([getpid(): "root"])
verify(selfUsage["root"]!.processCount == first["root"]!.processCount, "tree refreshed")
verify(r.sample([:]).isEmpty, "exit cleanup")
let sampler = AppSampler()
sampler.track([getpid(): "test"])
var callbacks = 0
sampler.poll { _ in callbacks += 1 }
sampler.track([:])
RunLoop.main.run(until: Date().addingTimeInterval(0.12))
verify(callbacks == 0, "ignore late callbacks after switch off")
sampler.track([getpid(): "test"])
for _ in 0..<10 { sampler.poll { _ in callbacks += 1 } }
RunLoop.main.run(until: Date().addingTimeInterval(0.35))
verify(callbacks == 1, "throttle burst requests")
print("All usage checks passed")
