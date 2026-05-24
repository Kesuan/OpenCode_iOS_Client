import SwiftUI

struct FileBrowserView: View {
    @State private var vm = FileBrowserViewModel()

    var body: some View {
        fileList
        .navigationTitle("Files")
        .navigationBarTitleDisplayMode(.inline)
        .task { await vm.loadFiles() }
    }

    private var breadcrumbsBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                Button("~") {
                    Task { await vm.loadFiles() }
                }
                .font(.caption.weight(.semibold))

                ForEach(Array(vm.breadcrumbs.enumerated()), id: \.offset) { index, crumb in
                    Image(systemName: "chevron.right")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                    Button(crumb) {
                        Task { await vm.navigateToBreadcrumb(index: index) }
                    }
                    .font(.caption)
                    .lineLimit(1)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .buttonStyle(.borderless)
        .background(.bar)
    }

    private var fileList: some View {
        List {
            breadcrumbsBar
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                .listRowBackground(Color(.systemBackground))

            if vm.isLoading && vm.files.isEmpty {
                ProgressView("Loading files...")
                    .frame(maxWidth: .infinity, minHeight: 240)
                    .listRowSeparator(.hidden)
            } else if let error = vm.error {
                InlineErrorView(message: error) {
                    Task { await vm.loadFiles(path: vm.currentPath) }
                }
                .frame(maxWidth: .infinity, minHeight: 240)
                .listRowSeparator(.hidden)
            } else if vm.files.isEmpty {
                ContentUnavailableView("Empty Directory", systemImage: "folder")
                    .frame(maxWidth: .infinity, minHeight: 240)
                    .listRowSeparator(.hidden)
            } else {
                if !vm.currentPath.isEmpty {
                    Button {
                        Task { await vm.navigateUp() }
                    } label: {
                        parentDirectoryRow
                    }
                    .buttonStyle(.plain)
                }

                ForEach(vm.files) { file in
                    if file.isDirectory {
                        Button {
                            Task { await vm.navigateTo(file) }
                        } label: {
                            fileRow(for: file)
                        }
                        .buttonStyle(.plain)
                    } else {
                        fileRow(for: file)
                    }
                }
            }
        }
        .listStyle(.plain)
        .refreshable { await vm.loadFiles(path: vm.currentPath) }
    }

    private var parentDirectoryRow: some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.up.circle")
                .font(.body)
                .foregroundStyle(.secondary)
                .frame(width: 24, height: 24)

            VStack(alignment: .leading, spacing: 2) {
                Text("Parent Directory")
                    .font(.body)
                    .foregroundStyle(.primary)
                Text("..")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    private func fileRow(for file: FileNode) -> some View {
        HStack(spacing: 12) {
            Image(systemName: iconName(for: file))
                .font(.body)
                .foregroundColor(file.isDirectory ? .accentColor : .secondary)
                .frame(width: 24, height: 24)

            VStack(alignment: .leading, spacing: 2) {
                Text(file.name)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                if file.ignored == true {
                    Text("ignored")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 8)

            if file.isDirectory {
                Image(systemName: "chevron.right")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    private func iconName(for file: FileNode) -> String {
        guard !file.isDirectory else { return "folder" }

        switch URL(fileURLWithPath: file.name).pathExtension.lowercased() {
        case "swift":
            return "swift"
        case "json":
            return "curlybraces"
        case "md", "markdown", "txt", "log":
            return "doc.text"
        case "png", "jpg", "jpeg", "heic", "gif", "webp", "svg":
            return "photo"
        case "mp4", "mov", "m4v":
            return "film"
        case "zip", "gz", "tgz":
            return "archivebox"
        case "sh", "bash", "zsh", "fish":
            return "terminal"
        case "yml", "yaml", "toml", "plist", "xcconfig":
            return "slider.horizontal.3"
        default:
            return "doc"
        }
    }
}

#Preview {
    NavigationStack { FileBrowserView() }
}
