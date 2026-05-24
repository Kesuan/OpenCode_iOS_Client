import SwiftUI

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
        .background(Color(.systemBackground))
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
            .background(isSelected ? Color.accentColor.opacity(0.12) : Color.gray.opacity(0.15))
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var displayName: String {
        project.name ?? project.worktree.components(separatedBy: "/").last ?? project.worktree
    }

    private var projectColor: Color {
        let colors: [Color] = [.pink, .mint, .orange, .purple, .cyan, .green]
        let hash = abs(project.id.hashValue)
        return colors[hash % colors.count]
    }
}