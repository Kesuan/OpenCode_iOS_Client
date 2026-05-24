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
            AccessoryPickerLabel(
                title: currentName,
                systemImage: "terminal"
            )
        }
        .controlSize(.small)
        .opencodeAccessoryControlStyle()
    }
}
