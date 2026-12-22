import Foundation

/// Small local checkpoints for multi-step work. This stores task progress,
/// never passwords, account secrets, or other credential values.
enum TaskMemory {
    static let changed = Notification.Name("AivantaTaskMemoryChanged")
    struct Checkpoint: Codable, Identifiable {
        var id: UUID = UUID()
        var objective: String
        var steps: [String]
        var completed: [String]
        var next: String
        var updatedAt: Date = Date()
    }

    private struct Store: Codable {
        var active: Checkpoint?
        var paused: [Checkpoint] = []
        var recent: [Checkpoint] = []
    }

    private static let key = "taskMemory.v1"

    private static func read() -> Store {
        guard let data = UserDefaults.standard.data(forKey: key),
              let value = try? JSONDecoder().decode(Store.self, from: data) else { return Store() }
        return value
    }

    private static func write(_ store: Store) {
        if let data = try? JSONEncoder().encode(store) {
            UserDefaults.standard.set(data, forKey: key)
            NotificationCenter.default.post(name: changed, object: nil)
        }
    }

    static var active: Checkpoint? { read().active }

    @discardableResult
    static func begin(objective: String, steps: [String]) -> String {
        let goal = clean(objective, limit: 240)
        guard !goal.isEmpty else { return "error: task goal is empty" }
        var store = read()
        if var current = store.active,
           current.objective.localizedCaseInsensitiveCompare(goal) == .orderedSame {
            let safeSteps = steps.map { clean($0, limit: 180) }.filter { !$0.isEmpty }.prefix(20)
            if !safeSteps.isEmpty { current.steps = Array(safeSteps) }
            current.updatedAt = Date()
            store.active = current
            write(store)
            return "This task is already active. Continue at: \(current.next)"
        }
        if let current = store.active, current.objective.localizedCaseInsensitiveCompare(goal) != .orderedSame {
            store.paused.insert(current, at: 0)
            store.paused = Array(store.paused.prefix(5))
        }
        let safeSteps = steps.map { clean($0, limit: 180) }.filter { !$0.isEmpty }.prefix(20)
        store.active = Checkpoint(objective: goal, steps: Array(safeSteps), completed: [],
                                  next: safeSteps.first ?? "Work through the task and verify the result")
        write(store)
        return "Task checkpoint saved. Next: \(store.active?.next ?? "continue")"
    }

    @discardableResult
    static func progress(completed: [String], next: String) -> String {
        var store = read()
        guard var current = store.active else { return "error: no active task checkpoint" }
        for step in completed.map({ clean($0, limit: 180) }) where !step.isEmpty && !current.completed.contains(step) {
            current.completed.append(step)
        }
        if !next.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { current.next = clean(next, limit: 180) }
        current.updatedAt = Date()
        store.active = current
        write(store)
        return "Progress saved for \(current.objective). Next: \(current.next)"
    }

    @discardableResult
    static func complete(summary: String) -> String {
        var store = read()
        guard var current = store.active else { return "error: no active task checkpoint" }
        current.next = clean(summary, limit: 180)
        current.updatedAt = Date()
        store.recent.insert(current, at: 0)
        store.recent = Array(store.recent.prefix(5))
        store.active = nil
        write(store)
        return "Task marked complete: \(current.objective)"
    }

    @discardableResult
    static func resume(matching query: String) -> String {
        var store = read()
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let index = store.paused.firstIndex(where: { q.isEmpty || $0.objective.lowercased().contains(q) || q.contains($0.objective.lowercased()) }) else {
            return "error: no paused task matches that request"
        }
        if let current = store.active { store.paused.insert(current, at: 0) }
        store.active = store.paused.remove(at: index)
        store.active?.updatedAt = Date()
        write(store)
        return "Resumed \(store.active?.objective ?? "task"). Next: \(store.active?.next ?? "review progress")"
    }

    @discardableResult
    static func clear() -> String {
        UserDefaults.standard.removeObject(forKey: key)
        NotificationCenter.default.post(name: changed, object: nil)
        return "Task checkpoints cleared."
    }

    static var context: String {
        let store = read()
        var lines: [String] = []
        if let task = store.active {
            lines.append("ACTIVE TASK: \(task.objective)")
            if !task.completed.isEmpty { lines.append("Completed: " + task.completed.joined(separator: "; ")) }
            if !task.next.isEmpty { lines.append("Next step: \(task.next)") }
        }
        if !store.paused.isEmpty {
            lines.append("PAUSED TASKS: " + store.paused.prefix(3).map(\.objective).joined(separator: " | "))
        }
        return lines.isEmpty ? "" : "\n\nLocal task checkpoint (non-secret progress only):\n" + lines.joined(separator: "\n")
    }

    private static func clean(_ text: String, limit: Int) -> String {
        String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(limit))
    }
}
