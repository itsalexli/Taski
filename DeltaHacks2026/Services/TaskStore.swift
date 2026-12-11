import Foundation

/// Persistence for the two task lists the screens share.
protocol TaskStoring {
    func loadMarketplaceTasks() -> [TaskItem]?
    func saveMarketplaceTasks(tasks: [TaskItem])
    func loadMyTasks() -> [TaskItem]?
    func saveMyTasks(tasks: [TaskItem])
}

struct UserDefaultsTaskStore: TaskStoring {
    private let defaults: UserDefaults
    private let marketplaceKey = "savedTasks"
    private let myTasksKey = "myTasks"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func loadMarketplaceTasks() -> [TaskItem]? { load(key: marketplaceKey) }
    func saveMarketplaceTasks(tasks: [TaskItem]) { save(tasks: tasks, key: marketplaceKey) }
    func loadMyTasks() -> [TaskItem]? { load(key: myTasksKey) }
    func saveMyTasks(tasks: [TaskItem]) { save(tasks: tasks, key: myTasksKey) }

    private func load(key: String) -> [TaskItem]? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode([TaskItem].self, from: data)
    }

    private func save(tasks: [TaskItem], key: String) {
        guard let data = try? JSONEncoder().encode(tasks) else { return }
        defaults.set(data, forKey: key)
    }
}
