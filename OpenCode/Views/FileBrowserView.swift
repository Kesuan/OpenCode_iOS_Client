import SwiftUI

struct FileBrowserView: View {
    @State private var vm = FileBrowserViewModel()

    var body: some View {
        VStack(spacing: 0) {
            breadcrumbsBar
            fileList
        }
        .navigationTitle("Files")
        .navigationBarTitleDisplayMode(.inline)
        .task { await vm.loadFiles() }
        .refreshable { await vm.loadFiles(path: vm.currentPath) }
    }

    private var breadcrumbsBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                Button("~") {
                    Task { await vm.loadFiles() }
                }
                .font(.caption)
                .buttonStyle(.plain)

                ForEach(Array(vm.breadcrumbs.enumerated()), id: \.offset) { index, crumb in
                    Image(systemName: "chevron.right")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                    Button(crumb) {
                        Task { await vm.navigateToBreadcrumb(index: index) }
                    }
                    .font(.caption)
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .background(Color.gray.opacity(0.15))
    }

    private var fileList: some View {
        Group {
            if vm.isLoading && vm.files.isEmpty {
                VStack { Spacer(); ProgressView(); Spacer() }
            } else if let error = vm.error {
                VStack { Spacer(); Text(error).font(.caption).foregroundStyle(.red); Spacer() }
            } else if vm.files.isEmpty {
                VStack { Spacer(); Text("Empty directory").foregroundStyle(.secondary); Spacer() }
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if !vm.currentPath.isEmpty {
                            Button { Task { await vm.navigateUp() } } label: {
                                HStack { Image(systemName: "arrow.up").font(.caption); Text("..") }
                                    .padding(12)
                            }
                            Divider()
                        }
                        ForEach(vm.files) { file in
                            Button { Task { await vm.navigateTo(file) } } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: file.isDirectory ? "folder" : "doc")
                                        .font(.caption).foregroundStyle(.secondary)
                                    Text(file.name).font(.body).lineLimit(1)
                                    Spacer()
                                    if file.ignored == true { Text("ignored").font(.caption2).foregroundStyle(.tertiary) }
                                    Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
                                }.padding(12)
                            }.disabled(!file.isDirectory)
                            Divider()
                        }
                    }
                }
            }
        }
    }
}

#Preview {
    NavigationStack { FileBrowserView() }
}
