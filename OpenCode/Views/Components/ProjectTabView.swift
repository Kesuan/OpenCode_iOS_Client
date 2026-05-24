import SwiftUI

struct ProjectPickerBar: View {
    let projects: [ProjectInfo]
    let selectedID: String?
    let onSelect: (String) -> Void

    private var selectedProject: ProjectInfo? {
        projects.first { $0.id == selectedID } ?? projects.first
    }

    var body: some View {
        HStack {
            Menu {
                ForEach(projects) { project in
                    Button {
                        onSelect(project.id)
                    } label: {
                        HStack {
                            Text(projectDisplayName(project))
                            Spacer()
                            if project.id == selectedID {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    Circle()
                        .fill(colorForProject(selectedProject?.id ?? ""))
                        .frame(width: 10, height: 10)

                    VStack(alignment: .leading, spacing: 1) {
                        Text("Project")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(selectedProject.map(projectDisplayName) ?? "Project")
                            .font(.subheadline)
                            .fontWeight(.medium)
                            .lineLimit(1)
                    }

                    Image(systemName: "chevron.down")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .controlSize(.small)
            .opencodeAccessoryControlStyle()

            Spacer(minLength: 12)

            Text("\(projects.count) \(projects.count == 1 ? "project" : "projects")")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color(.systemBackground))
    }
}

struct ProjectTabBar: View {
    let projects: [ProjectInfo]
    let selectedID: String?
    let onSelect: (String) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(projects) { project in
                    ProjectTab(
                        project: project,
                        isSelected: project.id == selectedID,
                        onTap: { onSelect(project.id) }
                    )
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.vertical, 8)
        .background(.bar)
    }
}

struct ProjectTab: View {
    let project: ProjectInfo
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 6) {
                Circle()
                    .fill(projectColor)
                    .frame(width: 10, height: 10)

                Text(displayName)
                    .font(.subheadline)
                    .fontWeight(isSelected ? .semibold : .regular)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(isSelected ? Color(.secondarySystemBackground) : Color(.tertiarySystemBackground))
            .clipShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var displayName: String {
        projectDisplayName(project)
    }

    private var projectColor: Color {
        colorForProject(project.id)
    }
}

private func projectDisplayName(_ project: ProjectInfo) -> String {
    project.name ?? project.worktree.components(separatedBy: "/").last ?? project.worktree
}

private func colorForProject(_ projectID: String) -> Color {
    let colors: [Color] = [.pink, .mint, .orange, .purple, .cyan, .green]
    let hash = abs(projectID.hashValue)
    return colors[hash % colors.count]
}
