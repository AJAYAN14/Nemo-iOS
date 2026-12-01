import SwiftUI
import UniformTypeIdentifiers

// MARK: - 1. 本地导出文档包装 (SwiftUI FileDocument)

/// 备份文件导出文档模型（支持压缩与纯文本载荷）
public struct BackupExportDocument: FileDocument {
    public static var readableContentTypes: [UTType] { [.json, .plainText, .gzip, .data] }
    public static var writableContentTypes: [UTType] { [.data, .json, .plainText] }

    public var data: Data

    public init(data: Data) {
        self.data = data
    }

    public init(configuration: ReadConfiguration) throws {
        guard let regularData = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = regularData
    }

    public func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

// MARK: - 2. 恢复策略选择弹窗

/// 恢复策略选择弹窗（智能合并 vs 完全覆盖）
public struct RestoreStrategySheet: View {
    public let fileName: String
    public let onSelectStrategy: (ImportStrategy) -> Void
    public let onCancel: () -> Void

    public init(
        fileName: String,
        onSelectStrategy: @escaping (ImportStrategy) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.fileName = fileName
        self.onSelectStrategy = onSelectStrategy
        self.onCancel = onCancel
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("即将恢复备份: \(fileName)\n请选择以下数据处理方式：")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                strategyOptionCard(
                    title: "智能合并",
                    description: "保留本地已有学习记录，仅合并云端差异进度。冲突时以复习次数较多的记录为准。",
                    systemImage: "arrow.triangle.merge",
                    isRecommended: true,
                    isDestructive: false
                ) {
                    onSelectStrategy(.merge)
                }

                strategyOptionCard(
                    title: "完全覆盖",
                    description: "清空本地当前学习进度，严格恢复为云端备份状态。适合换机后首次全量还原。",
                    systemImage: "exclamationmark.triangle.fill",
                    isRecommended: false,
                    isDestructive: true
                ) {
                    onSelectStrategy(.replace)
                }
            }
            .padding(16)
        }
        .background(Color.nemoGroupedBackground)
        .nemoSheetContainer(title: "选择恢复方式", onClose: onCancel)
        .nemoModalPresentation(.form)
    }

    @ViewBuilder
    private func strategyOptionCard(
        title: String,
        description: String,
        systemImage: String,
        isRecommended: Bool,
        isDestructive: Bool,
        action: @escaping () -> Void
    ) -> some View {
        let accentColor: Color = isDestructive ? .red : .accentColor
        let containerBg: Color = isDestructive
            ? Color.red.opacity(0.10)
            : (isRecommended ? Color.accentColor.opacity(0.12) : Color.nemoSecondaryGroupedBackground)

        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: systemImage)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(accentColor)
                    .frame(width: 32)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(title)
                            .font(.headline.weight(.bold))
                            .foregroundStyle(isDestructive ? Color.red : (isRecommended ? Color.accentColor : Color.primary))

                        if isRecommended {
                            Text("推荐")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(Color.accentColor)
                                )
                        }
                    }

                    Text(description)
                        .font(.caption)
                        .foregroundStyle(isDestructive ? Color.red.opacity(0.85) : .secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.tertiary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(containerBg)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(accentColor.opacity(isRecommended || isDestructive ? 0.25 : 0.08), lineWidth: 1)
            }
        }
        .buttonStyle(.nemoPressable)
    }
}

// MARK: - 3. 恢复预览弹窗 (Dry-Run)

/// 恢复变更预览弹窗
public struct RestorePreviewSheet: View {
    public let preview: ImportPreview
    public let onConfirm: () -> Void
    public let onCancel: () -> Void

    public init(
        preview: ImportPreview,
        onConfirm: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.preview = preview
        self.onConfirm = onConfirm
        self.onCancel = onCancel
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if !preview.validationSummary.isEmpty {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "exclamationmark.circle.fill")
                            .foregroundStyle(.red)
                        Text("数据校验: \(preview.validationSummary)")
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.red.opacity(0.10))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                if preview.strategy == .merge {
                    NemoCard {
                        VStack(alignment: .leading, spacing: 12) {
                            statsGroup(
                                title: "词库合并：",
                                lines: [
                                    "• 新增: \(preview.wordInsertCount)",
                                    "• 更新: \(preview.wordUpdateCount)",
                                    "• 跳过: \(preview.wordSkipCount)"
                                ]
                            )

                            Divider()

                            statsGroup(
                                title: "语法合并：",
                                lines: [
                                    "• 新增: \(preview.grammarInsertCount)",
                                    "• 更新: \(preview.grammarUpdateCount)",
                                    "• 跳过: \(preview.grammarSkipCount)"
                                ]
                            )
                        }
                    }
                } else {
                    NemoCard {
                        VStack(alignment: .leading, spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("原有数据将受影响：")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.red)
                                Text("• 本地进度将被清空(\(preview.localWordStateCount + preview.localGrammarStateCount)条)")
                                    .font(.footnote)
                                    .foregroundStyle(.red)
                            }

                            Divider()

                            statsGroup(
                                title: "将导入：",
                                lines: [
                                    "• 词库: \(preview.wordInsertCount)",
                                    "• 语法: \(preview.grammarInsertCount)"
                                ]
                            )
                        }
                    }
                }

                NemoCard {
                    statsGroup(
                        title: "其他数据：",
                        lines: [
                            "• 新增错题: \(preview.wrongAnswerNewCount)",
                            "• 新增测验记录: \(preview.testRecordNewCount)",
                            "• 新增学习记录: \(preview.studyRecordNewCount)",
                            "• 新增收藏: \(preview.favoriteNewCount)"
                        ]
                    )
                }

                if preview.settingsWillChange {
                    Text("注：本次恢复将覆盖应用设置")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 4)
                }
            }
            .padding(16)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack(spacing: 12) {
                NemoFrostedGlassButton(
                    shape: Capsule(),
                    action: onCancel
                ) {
                    Text("取消")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                }

                NemoColoredGlassButton(
                    tint: preview.strategy == .replace ? .red : .blue,
                    cornerRadius: 24,
                    height: 48,
                    action: onConfirm
                ) {
                    Text("确认恢复")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 16)
            .background {
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .ignoresSafeArea(edges: .bottom)
            }
        }
        .background(Color.nemoGroupedBackground)
        .nemoSheetContainer(
            title: preview.strategy == .merge ? "合并恢复预览" : "覆盖恢复预览",
            onClose: onCancel
        )
        .nemoModalPresentation(.form)
    }

    @ViewBuilder
    private func statsGroup(title: String, lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)

            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(line)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }
}

// MARK: - 4. 恢复成功结算明细弹窗

/// 恢复成功结算明细结构
private struct RestoreDetailStats {
    let wordUpdate: String
    let wordInsert: String
    let wordSkip: String
    let grammarUpdate: String
    let grammarInsert: String
    let grammarSkip: String
    let validationNote: String?

    static func parse(from message: String) -> RestoreDetailStats {
        var wordUpdate = "0"
        var wordInsert = "0"
        var wordSkip = "0"
        var grammarUpdate = "0"
        var grammarInsert = "0"
        var grammarSkip = "0"
        var validationNote: String? = nil

        let wordPattern = #"单词:\s*更新(\d+)\s*/\s*新增(\d+)\s*/\s*跳过(\d+)"#
        if let groups = firstRegexGroups(pattern: wordPattern, in: message), groups.count == 3 {
            wordUpdate = groups[0]
            wordInsert = groups[1]
            wordSkip = groups[2]
        }

        let grammarPattern = #"语法:\s*更新(\d+)\s*/\s*新增(\d+)\s*/\s*跳过(\d+)"#
        if let groups = firstRegexGroups(pattern: grammarPattern, in: message), groups.count == 3 {
            grammarUpdate = groups[0]
            grammarInsert = groups[1]
            grammarSkip = groups[2]
        }

        let validationPrefix = "校验提示:"
        if let range = message.range(of: validationPrefix) {
            let trimmed = message[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                validationNote = trimmed
            }
        }

        return RestoreDetailStats(
            wordUpdate: wordUpdate,
            wordInsert: wordInsert,
            wordSkip: wordSkip,
            grammarUpdate: grammarUpdate,
            grammarInsert: grammarInsert,
            grammarSkip: grammarSkip,
            validationNote: validationNote
        )
    }

    private static func firstRegexGroups(pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range), match.numberOfRanges >= 4 else {
            return nil
        }
        return (1..<match.numberOfRanges).compactMap { idx in
            guard let swiftRange = Range(match.range(at: idx), in: text) else { return nil }
            return String(text[swiftRange])
        }
    }
}

/// 恢复成功结算弹窗
public struct RestoreSuccessSheet: View {
    public let message: String
    public let isFromLogin: Bool
    public let onConfirm: () -> Void

    public init(
        message: String,
        isFromLogin: Bool = false,
        onConfirm: @escaping () -> Void
    ) {
        self.message = message
        self.isFromLogin = isFromLogin
        self.onConfirm = onConfirm
    }

    private var stats: RestoreDetailStats {
        RestoreDetailStats.parse(from: message)
    }

    public var body: some View {
        VStack(spacing: 20) {
            Spacer().frame(height: 8)

            ZStack {
                Circle()
                    .fill(Color.green.opacity(0.14))
                    .frame(width: 64, height: 64)

                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 38))
                    .foregroundStyle(.green)
            }

            VStack(spacing: 6) {
                Text("档案恢复成功")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.primary)

                Text("云端学习档案已安全同步至本机")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            NemoCard {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("词库档案")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text("更新: \(stats.wordUpdate)  /  新增: \(stats.wordInsert)  /  跳过: \(stats.wordSkip)")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }

                    Divider()

                    VStack(alignment: .leading, spacing: 4) {
                        Text("语法档案")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text("更新: \(stats.grammarUpdate)  /  新增: \(stats.grammarInsert)  /  跳过: \(stats.grammarSkip)")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }

                    if let note = stats.validationNote {
                        Divider()
                        Text("校验说明: \(note)")
                            .font(.caption)
                            .foregroundStyle(Color.accentColor)
                    }
                }
            }

            NemoColoredGlassButton(
                tint: .blue,
                cornerRadius: 24,
                height: 50,
                action: onConfirm
            ) {
                Text(isFromLogin ? "开启学习之旅" : "完成")
                    .font(.body.weight(.bold))
                    .foregroundStyle(.white)
            }
            .padding(.top, 4)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(Color.nemoGroupedBackground)
        .interactiveDismissDisabled()
        .nemoModalPresentation(.fitted)
        .nemoSheetSurface()
    }
}
