import SwiftUI

struct ModelPickerView: View {
    let currentModelName: String
    let currentVariantName: String
    let hasVariants: Bool
    let groupedModels: [String: [ModelInfo]]
    let sortedProviders: [String]
    let isSelected: (ModelInfo) -> Bool
    let onModelChange: (String) -> Void

    var body: some View {
        Menu {
            menuContent
        } label: {
            labelContent
        }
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
                        onModelChange(model.id)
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
        HStack(spacing: 4) {
            Image(systemName: "cpu")
                .font(.caption)
            Text(currentModelName)
                .font(.caption)
                .fontWeight(.medium)
            if hasVariants {
                Text("/")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(currentVariantName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color.gray.opacity(0.15))
        .clipShape(RoundedRectangle(cornerRadius: 6))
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
            ForEach(variants, id: \.self) { variant in
                Button(variant) {
                    onVariantChange(variant)
                }
            }
        } label: {
            HStack(spacing: 2) {
                Image(systemName: "brain")
                    .font(.caption)
                Text(currentVariant)
                    .font(.caption)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(Color.gray.opacity(0.15))
            .clipShape(RoundedRectangle(cornerRadius: 4))
        }
    }
}
