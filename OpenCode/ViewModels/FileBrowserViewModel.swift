import Foundation

@Observable
final class FileBrowserViewModel {
    var currentPath = ""
    var files: [FileNode] = []
    var isLoading = false
    var error: String?
    var breadcrumbs: [String] = []

    private let api: APIClient

    init(api: APIClient = .shared) {
        self.api = api
    }

    var currentDirectory: String {
        currentPath.isEmpty ? "/" : currentPath
    }

    @MainActor
    func loadFiles(path: String = "") async {
        currentPath = path
        breadcrumbs = path.split(separator: "/").map(String.init)
        isLoading = true
        error = nil
        do {
            files = try await api.listFiles(path: path)
        } catch {
            self.error = error.localizedDescription
        }
        isLoading = false
    }

    @MainActor
    func navigateTo(_ node: FileNode) async {
        guard node.isDirectory else { return }
        await loadFiles(path: node.path)
    }

    @MainActor
    func navigateUp() async {
        let parent = currentPath.split(separator: "/").dropLast().joined(separator: "/")
        await loadFiles(path: parent)
    }

    @MainActor
    func navigateToBreadcrumb(index: Int) async {
        let path = breadcrumbs.prefix(index + 1).joined(separator: "/")
        await loadFiles(path: path)
    }
}
