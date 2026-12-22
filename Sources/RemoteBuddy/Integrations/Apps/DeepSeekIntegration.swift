import Foundation

enum DeepSeekIntegration {
    static let definition = AppIntegrationDefinition(
        integration: .deepSeek,
        presetApplication: .deepSeekHarness,
        bundleIdentifier: "com.deepseek.dsh",
        title: "DeepSeek Harness",
        detailKey: "application_integration.deepSeek.detail",
        focus: ComposerFocusProfile(
            verifiedTextAreaLabelPrefixes: ["message or run a task", "发消息或创建任务"],
            verifiedOnly: true
        )
    )
}
