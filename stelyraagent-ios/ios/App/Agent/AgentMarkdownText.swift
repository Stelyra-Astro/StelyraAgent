import SwiftUI
import MarkdownUI

enum AgentMarkdownRenderer {
    static func render(_ markdown: String) -> AttributedString {
        (try? AttributedString(markdown: markdown)) ?? AttributedString(markdown)
    }
}

struct AgentMarkdownText: View {
    let markdown: String

    var body: some View {
        Markdown(markdown)
            .markdownImageProvider(.asset)
            .markdownInlineImageProvider(.asset)
            .markdownTextStyle { ForegroundColor(AppTheme.text) }
            .foregroundStyle(AppTheme.text)
            .tint(AppTheme.blue)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
