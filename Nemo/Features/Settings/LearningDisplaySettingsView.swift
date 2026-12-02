//
//  LearningDisplaySettingsView.swift
//  Nemo
//

import SwiftUI

/// 学习界面字体与排版设置页面（对齐 Android LearningDisplaySettingsScreen）
public struct LearningDisplaySettingsView: View {
    @State private var displayStore = LearningDisplaySettingsStore.shared
    @State private var previewTab: Int = 0
    @State private var controlTab: Int = 0

    public init() {}

    private var settings: LearningDisplaySettings {
        displayStore.settings
    }

    public var body: some View {
        VStack(spacing: 14) {
            // 1. 顶部实时预览卡片
            previewCard
                .padding(.horizontal, 16)
                .padding(.top, 8)

            // 2. 控制分组分段切换器
            Picker("排版分类", selection: $controlTab) {
                Text("常用").tag(0)
                Text("字号微调").tag(1)
                Text("字重与字距").tag(2)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)

            // 3. 参数调节区
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 12) {
                    if controlTab == 0 {
                        commonControlSection
                    } else if controlTab == 1 {
                        fontSizeControlSection
                    } else {
                        fontWeightControlSection
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
        }
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
        .navigationTitle("学习界面排版")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    displayStore.reset()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                }
                .disabled(settings.isDefault)
                .accessibilityLabel("恢复默认排版")
            }
        }
    }

    // MARK: - 实时效果预览卡片

    private var previewCard: some View {
        VStack(spacing: 12) {
            Picker("预览卡片", selection: $previewTab) {
                Text("单词卡片").tag(0)
                Text("语法卡片").tag(1)
            }
            .pickerStyle(.segmented)

            ScrollView(.vertical, showsIndicators: false) {
                if previewTab == 0 {
                    wordPreviewContent
                } else {
                    grammarPreviewContent
                }
            }
            .frame(height: 215)
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var wordPreviewContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("準備")
                .font(settings.japaneseFont(
                    size: 38 * settings.effectiveTitleScale,
                    weight: settings.titleWeight.weight
                ))
                .tracking(settings.resolvedTracking(-0.6))
                .foregroundStyle(.primary)

            Text("じゅんび")
                .font(settings.japaneseFont(
                    size: 19 * settings.effectiveReadingScale,
                    weight: settings.readingWeight.weight
                ))
                .tracking(settings.resolvedTracking())
                .foregroundStyle(Color.blue)
                .padding(.top, 4)

            HStack(spacing: 6) {
                previewTag("N2", color: .indigo)
                previewTag("名・他サ", color: .secondary)
            }
            .padding(.top, 8)

            Text("准备，预备")
                .font(.system(size: 20 * settings.effectiveMeaningScale, weight: settings.meaningWeight.weight))
                .tracking(settings.resolvedTracking())
                .lineSpacing(6 * settings.effectiveLineSpacingScale)
                .foregroundStyle(.primary)
                .padding(.top, 12)

            VStack(alignment: .leading, spacing: 3) {
                NemoFuriganaText(
                    "旅行[りょこう]の 準備[じゅんび]を する。",
                    baseFont: settings.japaneseFont(
                        size: 16 * settings.effectiveExampleScale,
                        weight: settings.exampleWeight.weight
                    ),
                    baseColor: .primary,
                    furiganaFontSize: 10 * settings.effectiveFuriganaScale,
                    furiganaColor: .secondary
                )
                Text("做旅行的准备。")
                    .font(.system(size: 14 * settings.effectiveExampleScale))
                    .tracking(settings.resolvedTracking())
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var grammarPreviewContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("～うちに")
                .font(settings.japaneseFont(
                    size: 32 * settings.effectiveTitleScale,
                    weight: settings.titleWeight.weight
                ))
                .tracking(settings.resolvedTracking(-0.5))
                .foregroundStyle(.primary)

            HStack(spacing: 6) {
                previewTag("N3", color: .indigo)
            }
            .padding(.top, 8)

            Text("接续")
                .font(.system(size: 12 * settings.effectiveLabelScale, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.top, 12)

            Text("动词辞书形・ない形・形容词 + うちに")
                .font(.system(size: 15 * settings.effectiveMeaningScale, weight: .medium))
                .tracking(settings.resolvedTracking())
                .lineSpacing(5 * settings.effectiveLineSpacingScale)
                .padding(.top, 4)

            Text("解释")
                .font(.system(size: 12 * settings.effectiveLabelScale, weight: .medium))
                .foregroundStyle(Color.blue)
                .padding(.top, 10)

            Text("趁着某种状态还没有发生变化之前，做某事。")
                .font(.system(size: 16 * settings.effectiveMeaningScale, weight: settings.meaningWeight.weight))
                .tracking(settings.resolvedTracking())
                .lineSpacing(5 * settings.effectiveLineSpacingScale)
                .padding(.top, 4)

            VStack(alignment: .leading, spacing: 3) {
                NemoFuriganaText(
                    "忘[わす]れない うちに メモして おこう。",
                    baseFont: settings.japaneseFont(
                        size: 16 * settings.effectiveExampleScale,
                        weight: settings.exampleWeight.weight
                    ),
                    baseColor: .primary,
                    furiganaFontSize: 10 * settings.effectiveFuriganaScale,
                    furiganaColor: .secondary
                )
                Text("趁着还没忘记，先记下来吧。")
                    .font(.system(size: 14 * settings.effectiveExampleScale))
                    .tracking(settings.resolvedTracking())
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func previewTag(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 11 * settings.effectiveLabelScale, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(color.opacity(0.12))
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }

    // MARK: - 1. 常用控制页

    private var commonControlSection: some View {
        VStack(spacing: 12) {
            // 快捷预设
            let presets: [(Double, String)] = [
                (0.90, "紧凑"),
                (1.00, "标准"),
                (1.15, "舒适"),
                (1.30, "大号")
            ]
            HStack(spacing: 8) {
                ForEach(presets, id: \.0) { scale, label in
                    let isSelected = scale == 1.00 ? settings.isDefault : abs(settings.globalFontScale - scale) < 0.02
                    Button {
                        var updated = settings
                        updated.globalFontScale = scale
                        updated.wordTitleScale = LearningDisplaySettings.defaultScale
                        updated.readingScale = LearningDisplaySettings.defaultScale
                        updated.meaningScale = LearningDisplaySettings.defaultScale
                        updated.exampleScale = LearningDisplaySettings.defaultScale
                        updated.furiganaScale = LearningDisplaySettings.defaultScale
                        displayStore.update(updated)
                    } label: {
                        Text(label)
                            .font(.system(size: 14, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? Color.accentColor : .primary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(isSelected ? Color.accentColor.opacity(0.14) : Color(uiColor: .systemGroupedBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(12)
            .background(Color(uiColor: .secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

            VStack(spacing: 0) {
                stepperRow(
                    title: "整体字号缩放",
                    value: settings.globalFontScale,
                    min: LearningDisplaySettings.minGlobalScale,
                    max: LearningDisplaySettings.maxGlobalScale
                ) { next in
                    var updated = settings
                    updated.globalFontScale = next
                    displayStore.update(updated)
                }

                Divider().padding(.leading, 16)

                pillRow(
                    title: "行距",
                    options: [(0.90, "紧凑"), (1.00, "标准"), (1.20, "舒适")],
                    selected: closestLineOption(settings.lineSpacingScale)
                ) { spacing in
                    var updated = settings
                    updated.lineSpacingScale = spacing
                    displayStore.update(updated)
                }

                Divider().padding(.leading, 16)

                pillRow(
                    title: "日语字体风格",
                    options: [
                        (LearningJapaneseFontStyle.serif, "衬线体"),
                        (LearningJapaneseFontStyle.sansSerif, "无衬线")
                    ],
                    selected: settings.japaneseFontStyle
                ) { style in
                    var updated = settings
                    updated.japaneseFontStyle = style
                    displayStore.update(updated)
                }
            }
            .background(Color(uiColor: .secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    // MARK: - 2. 字号微调页

    private var fontSizeControlSection: some View {
        VStack(spacing: 0) {
            stepperRow(
                title: "词条与语法标题",
                value: settings.wordTitleScale,
                min: LearningDisplaySettings.minItemScale,
                max: LearningDisplaySettings.maxTitleScale
            ) { next in
                var updated = settings
                updated.wordTitleScale = next
                displayStore.update(updated)
            }

            Divider().padding(.leading, 16)

            stepperRow(
                title: "假名读音",
                value: settings.readingScale,
                min: LearningDisplaySettings.minItemScale,
                max: LearningDisplaySettings.maxItemScale
            ) { next in
                var updated = settings
                updated.readingScale = next
                displayStore.update(updated)
            }

            Divider().padding(.leading, 16)

            stepperRow(
                title: "释义与解析",
                value: settings.meaningScale,
                min: LearningDisplaySettings.minItemScale,
                max: LearningDisplaySettings.maxItemScale
            ) { next in
                var updated = settings
                updated.meaningScale = next
                displayStore.update(updated)
            }

            Divider().padding(.leading, 16)

            stepperRow(
                title: "例句正文",
                value: settings.exampleScale,
                min: LearningDisplaySettings.minItemScale,
                max: LearningDisplaySettings.maxItemScale
            ) { next in
                var updated = settings
                updated.exampleScale = next
                displayStore.update(updated)
            }

            Divider().padding(.leading, 16)

            stepperRow(
                title: "例句振假名",
                value: settings.furiganaScale,
                min: LearningDisplaySettings.minFuriganaScale,
                max: LearningDisplaySettings.maxItemScale
            ) { next in
                var updated = settings
                updated.furiganaScale = next
                displayStore.update(updated)
            }
        }
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - 3. 字重与字距页

    private var fontWeightControlSection: some View {
        VStack(spacing: 0) {
            pillRow(
                title: "词条与语法标题字重",
                options: [
                    (LearningFontWeightOption.regular, "常规"),
                    (LearningFontWeightOption.medium, "适中"),
                    (LearningFontWeightOption.bold, "粗体"),
                    (LearningFontWeightOption.extraBold, "特粗")
                ],
                selected: settings.titleWeight
            ) { weight in
                var updated = settings
                updated.titleWeight = weight
                displayStore.update(updated)
            }

            Divider().padding(.leading, 16)

            pillRow(
                title: "假名读音字重",
                options: [
                    (LearningFontWeightOption.regular, "常规"),
                    (LearningFontWeightOption.medium, "适中"),
                    (LearningFontWeightOption.bold, "粗体")
                ],
                selected: settings.readingWeight
            ) { weight in
                var updated = settings
                updated.readingWeight = weight
                displayStore.update(updated)
            }

            Divider().padding(.leading, 16)

            pillRow(
                title: "释义与解析字重",
                options: [
                    (LearningBodyWeight.lighter, "轻盈"),
                    (LearningBodyWeight.standard, "标准"),
                    (LearningBodyWeight.bold, "加粗")
                ],
                selected: settings.meaningWeight
            ) { weight in
                var updated = settings
                updated.meaningWeight = weight
                displayStore.update(updated)
            }

            Divider().padding(.leading, 16)

            pillRow(
                title: "例句正文字重",
                options: [
                    (LearningFontWeightOption.regular, "常规"),
                    (LearningFontWeightOption.medium, "适中"),
                    (LearningFontWeightOption.bold, "粗体")
                ],
                selected: settings.exampleWeight
            ) { weight in
                var updated = settings
                updated.exampleWeight = weight
                displayStore.update(updated)
            }

            Divider().padding(.leading, 16)

            pillRow(
                title: "字间距",
                options: [
                    (LearningLetterSpacing.tight, "紧凑"),
                    (LearningLetterSpacing.standard, "标准"),
                    (LearningLetterSpacing.wide, "宽松")
                ],
                selected: settings.letterSpacing
            ) { spacing in
                var updated = settings
                updated.letterSpacing = spacing
                displayStore.update(updated)
            }
        }
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - 通用控制行组件

    private func stepperRow(
        title: String,
        value: Double,
        min: Double,
        max: Double,
        onValueChange: @escaping (Double) -> Void
    ) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.primary)

            Spacer()

            HStack(spacing: 10) {
                Button {
                    let next = ((value - 0.05) * 20).rounded() / 20
                    onValueChange(Swift.max(min, next))
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 13, weight: .bold))
                        .frame(width: 30, height: 30)
                        .background(Color(uiColor: .systemGroupedBackground))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(value <= min + 0.001)

                Text(String(format: "%.2fx", value))
                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                    .frame(width: 54, alignment: .center)

                Button {
                    let next = ((value + 0.05) * 20).rounded() / 20
                    onValueChange(Swift.min(max, next))
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .bold))
                        .frame(width: 30, height: 30)
                        .background(Color(uiColor: .systemGroupedBackground))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(value >= max - 0.001)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func pillRow<T: Hashable>(
        title: String,
        options: [(T, String)],
        selected: T,
        onSelect: @escaping (T) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.primary)

            HStack(spacing: 8) {
                ForEach(options, id: \.0) { option, label in
                    let isSelected = option == selected
                    Button {
                        onSelect(option)
                    } label: {
                        Text(label)
                            .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(isSelected ? Color.accentColor.opacity(0.14) : Color(uiColor: .systemGroupedBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func closestLineOption(_ value: Double) -> Double {
        let options = [0.90, 1.00, 1.20]
        return options.min(by: { abs($0 - value) < abs($1 - value) }) ?? 1.00
    }
}
