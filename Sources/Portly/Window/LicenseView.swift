import SwiftUI

struct LicenseView: View {
    // build-app.sh copies LICENSE into Contents/Resources; SwiftPM resources are not used.
    private static let text: String = Bundle.main.url(forResource: "LICENSE", withExtension: nil)
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        ?? "Licensed under the Apache License, Version 2.0. The license file is missing from this build."

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                Text(Self.text)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
            }
            .accessibilityLabel("License text")
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.seal")
                .font(.title2)
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text("Apache License 2.0")
                    .font(.headline)
                Text("Open source · © 2026 Synthel")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}
