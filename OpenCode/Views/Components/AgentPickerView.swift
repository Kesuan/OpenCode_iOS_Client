import SwiftUI

struct SimpleAgentPicker: View {
    let currentName: String
    let agentNames: [String]
    let onSelect: (String) -> Void

    var body: some View {
        Menu {
            ForEach(agentNames, id: \.self) { name in
                Button {
                    onSelect(name)
                } label: {
                    Text(name)
                }
            }
        } label: {
            Text(currentName)
                .font(.caption)
                .fontWeight(.medium)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.gray.opacity(0.15))
                .clipShape(RoundedRectangle(cornerRadius: 6))
        }
    }
}
