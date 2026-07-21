import SwiftUI

struct ModelPickerView: View {
    let currentModelName: String
    let currentVariantName: String
    let hasVariants: Bool
    let groupedModels: [String: [ModelInfo]]
    let sortedProviders: [String]
    let isSelected: (ModelInfo) -> Bool
    let onModelChange: (ModelInfo) -> Void

    var body: some View {
        Menu {
            menuContent
        } label: {
            labelContent
        }
        .opencodeToolbarPickerStyle()
    }

    @ViewBuilder
    private var menuContent: some View {
        ForEach(sortedProviders, id: \.self) { provider in
            providerSection(provider)
        }
    }

    @ViewBuilder
    private func providerSection(_ provider: String) -> some View {
        if let models = groupedModels[provider] {
            Section(header: Text(provider)) {
                ForEach(models) { model in
                    Button {
                        onModelChange(model)
                    } label: {
                        HStack {
                            Text(model.name)
                            Spacer()
                            if isSelected(model) {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var labelContent: some View {
        let subtitleText: String? = {
            guard hasVariants else { return nil }
            return currentVariantName == "Default" ? nil : currentVariantName
        }()
        AccessoryPickerLabel(
            title: currentModelName,
            subtitle: subtitleText,
            systemImage: "cpu"
        )
    }
}

struct VariantPickerView: View {
    let currentVariant: String
    let variants: [String]
    let onVariantChange: (String?) -> Void

    var body: some View {
        Menu {
            Button("Default") {
                onVariantChange(nil)
            }
            ForEach(variants.filter { $0 != "default" }, id: \.self) { variant in
                Button(variant) {
                    onVariantChange(variant)
                }
            }
        } label: {
            AccessoryPickerLabel(
                title: currentVariant,
                systemImage: "brain"
            )
        }
        .opencodeToolbarPickerStyle()
    }
}
