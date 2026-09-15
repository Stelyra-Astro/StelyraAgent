import SwiftUI

enum AgentMarkdownRenderer {
    static func render(_ markdown: String) -> AttributedString {
        (try? AttributedString(markdown: markdown)) ?? AttributedString(markdown)
    }
}

struct AgentMarkdownText: View {
    let markdown: String

    var body: some View {
        Text(AgentMarkdownRenderer.render(markdown))
            .font(.body)
            .foregroundStyle(AppTheme.text)
            .tint(AppTheme.blue)
            .fixedSize(horizontal: false, vertical: true)
    }
}
