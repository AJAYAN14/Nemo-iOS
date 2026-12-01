import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

private struct VerbRuleItem: Identifiable {
    let id = UUID()
    let group: String
    let rule: String
    let examples: [String]
}

private struct VerbConjugationForm: Identifiable {
    let id: Int
    let prefix: String
    let title: String
    let usage: String
    let tintColor: Color
    let rules: [VerbRuleItem]
}

/// 日语动词活用手册视图（覆盖三大分类与 13 种常用变形规则）
public struct VerbConjugationHandbookView: View {
    @State private var expandedId: Int? = 1

    public init() {}

    private let forms: [VerbConjugationForm] = [
        VerbConjugationForm(
            id: 1, prefix: "1. ", title: "辞书形（基本形 / 原形）",
            usage: "动词在字典里的原始形态。用于普通体的现在时/将来时，或连接特定语法（如「～ことができる」）。",
            tintColor: .blue,
            rules: [
                VerbRuleItem(group: "一类动词 (五段)", rule: "词尾必定是「う」段假名。", examples: ["書く (かく / 写)", "飲む (のむ / 喝)"]),
                VerbRuleItem(group: "二类动词 (一段)", rule: "词尾必定是「る」，且倒数第二个音在「い」或「え」段。", examples: ["食べる (たべる / 吃)", "見る (みる / 看)"]),
                VerbRuleItem(group: "三类动词 (不规则)", rule: "只有两个特定动词。", examples: ["する (做)", "来る (くる / 来)"])
            ]
        ),
        VerbConjugationForm(
            id: 2, prefix: "2. ", title: "ます形（礼貌体）",
            usage: "日语中最基础、最礼貌的表达方式（敬体）。",
            tintColor: .indigo,
            rules: [
                VerbRuleItem(group: "一类动词", rule: "词尾「う」段假名变同行「い」段假名 + ます。", examples: ["書く → 書きます (かきます)", "飲む → 飲みます (のみます)"]),
                VerbRuleItem(group: "二类动词", rule: "去掉词尾的「る」 + ます。", examples: ["食べる → 食べます (たべます)", "見る → 見ます (みます)"]),
                VerbRuleItem(group: "三类动词", rule: "特殊记忆。", examples: ["する → します", "来る → 来ます (きます)"])
            ]
        ),
        VerbConjugationForm(
            id: 3, prefix: "3. ", title: "て形（连接与请求）",
            usage: "用于表示动作的先后顺序、原因、中顿，或与「～てください」连用表示请求。一类动词有音便现象。",
            tintColor: .green,
            rules: [
                VerbRuleItem(group: "一类动词", rule: "【促音便】う,つ,る结尾 → って\n【拨音便】ぬ,ぶ,む结尾 → んで\n【イ音便】く,ぐ结尾 → いて/いで\n【特殊】す结尾 → して。行く(いく) → 行って(いって)", examples: ["買う(かう) → 買って(かって)", "飲む(のむ) → 飲んで(のんで)", "書く(かく) → 書いて(かいて)", "話す(はなす) → 話して(はなして)"]),
                VerbRuleItem(group: "二类动词", rule: "去掉词尾的「る」 + て。", examples: ["食べる → 食べて (たべて)", "見る → 見て (みて)"]),
                VerbRuleItem(group: "三类动词", rule: "特殊记忆。", examples: ["する → して", "来る → 来て (きて)"])
            ]
        ),
        VerbConjugationForm(
            id: 4, prefix: "4. ", title: "た形（普通体过去式）",
            usage: "表达动作已经发生（普通体的过去式）。变形规则与「て形」完全一致，只需把て/で换成た/だ。",
            tintColor: .teal,
            rules: [
                VerbRuleItem(group: "一类动词", rule: "依照「て形」的音便规则，将尾音换成 た/だ。", examples: ["買う → 買った (かった)", "飲む → 飲んだ (のんだ)", "書く → 書いた (かいた)"]),
                VerbRuleItem(group: "二类动词", rule: "去掉词尾的「る」 + た。", examples: ["食べる → 食べた (たべた)", "見る → 見た (みた)"]),
                VerbRuleItem(group: "三类动词", rule: "特殊记忆。", examples: ["する → した", "来る → 来た (きた)"])
            ]
        ),
        VerbConjugationForm(
            id: 5, prefix: "5. ", title: "ない形（普通体否定）",
            usage: "表达否定意义（普通体），或连接「～ないでください」（请不要做...）。",
            tintColor: .red,
            rules: [
                VerbRuleItem(group: "一类动词", rule: "词尾「う」段变同行「あ」段 + ない。（※注意：词尾为「う」时变「わ」，不是「あ」）", examples: ["書く → 書かない (かかない)", "買う → 買わない (かわない / 特殊)"]),
                VerbRuleItem(group: "二类动词", rule: "去掉词尾的「る」 + ない。", examples: ["食べる → 食べない (たべない)", "見る → 見ない (みない)"]),
                VerbRuleItem(group: "三类动词", rule: "特殊记忆。", examples: ["する → しない", "来る → 来ない (こない)"])
            ]
        ),
        VerbConjugationForm(
            id: 6, prefix: "6. ", title: "意志形（劝诱 / 决心）",
            usage: "表达说话人的决心、意愿，或提议“一起做某事吧”。",
            tintColor: .orange,
            rules: [
                VerbRuleItem(group: "一类动词", rule: "词尾「う」段变同行「お」段 + う。", examples: ["書く → 書こう (かこう)", "行く → 行こう (いこう)"]),
                VerbRuleItem(group: "二类动词", rule: "去掉词尾的「る」 + よう。", examples: ["食べる → 食べよう (たべよう)", "見る → 見よう (みよう)"]),
                VerbRuleItem(group: "三类动词", rule: "特殊记忆。", examples: ["する → しよう", "来る → 来よう (こよう)"])
            ]
        ),
        VerbConjugationForm(
            id: 7, prefix: "7. ", title: "命令形",
            usage: "强硬地命令他人做某事，常用于男性粗鲁用语、标语、紧急情况。",
            tintColor: .red,
            rules: [
                VerbRuleItem(group: "一类动词", rule: "词尾「う」段变同行「え」段。", examples: ["書く → 書け (かけ)", "行く → 行け (いけ)"]),
                VerbRuleItem(group: "二类动词", rule: "去掉词尾的「る」 + ろ。", examples: ["食べる → 食べろ (たべろ)", "見る → 見ろ (みろ)"]),
                VerbRuleItem(group: "三类动词", rule: "特殊记忆。", examples: ["する → しろ / せよ", "来る → 来い (こい)"])
            ]
        ),
        VerbConjugationForm(
            id: 8, prefix: "8. ", title: "禁止形",
            usage: "强硬地命令他人“不准做某事”。",
            tintColor: .pink,
            rules: [
                VerbRuleItem(group: "所有动词", rule: "直接在【辞书形 (原形)】后 + な。", examples: ["書く → 書くな (かくな)", "食べる → 食べるな (たべるな)", "する → するな", "来る → 来るな (くるな)"])
            ]
        ),
        VerbConjugationForm(
            id: 9, prefix: "9. ", title: "条件形（ば形）",
            usage: "表示假定条件，即“如果……的话”。",
            tintColor: .cyan,
            rules: [
                VerbRuleItem(group: "一类动词", rule: "词尾「う」段变同行「え」段 + ば。", examples: ["書く → 書けば (かけば)", "行く → 行けば (いけば)"]),
                VerbRuleItem(group: "二类动词", rule: "去掉词尾的「る」 + れば。", examples: ["食べる → 食べれば (たべれば)", "見る → 見れば (みれば)"]),
                VerbRuleItem(group: "三类动词", rule: "特殊记忆。", examples: ["する → すれば", "来る → 来れば (くれば)"])
            ]
        ),
        VerbConjugationForm(
            id: 10, prefix: "10. ", title: "可能形",
            usage: "表示能力或客观条件允许，即“能够做某事”。",
            tintColor: .purple,
            rules: [
                VerbRuleItem(group: "一类动词", rule: "词尾「う」段变同行「え」段 + る。", examples: ["書く → 書ける (かける)", "話す → 話せる (はなせる)"]),
                VerbRuleItem(group: "二类动词", rule: "去掉词尾的「る」 + られる。", examples: ["食べる → 食べられる", "見る → 見られる"]),
                VerbRuleItem(group: "三类动词", rule: "特殊记忆。する 的可能形是一个全新的词。", examples: ["する → できる", "来る → 来られる (こられる)"])
            ]
        ),
        VerbConjugationForm(
            id: 11, prefix: "11. ", title: "被动形（受身）",
            usage: "表示动作的承受者（被做某事），也可表示受害或间接尊敬。",
            tintColor: .pink,
            rules: [
                VerbRuleItem(group: "一类动词", rule: "词尾「う」段变同行「あ」段 + れる。（※尾音「う」变「わ」）", examples: ["書く → 書かれる (かかれる)", "言う → 言われる (いわれる)"]),
                VerbRuleItem(group: "二类动词", rule: "去掉词尾的「る」 + られる。（形式与可能形完全一致）", examples: ["食べる → 食べられる", "見る → 見られる"]),
                VerbRuleItem(group: "三类动词", rule: "特殊记忆。", examples: ["する → される", "来る → 来られる (こられる)"])
            ]
        ),
        VerbConjugationForm(
            id: 12, prefix: "12. ", title: "使役形",
            usage: "表示让某人做某事，或者允许某人做某事。",
            tintColor: .orange,
            rules: [
                VerbRuleItem(group: "一类动词", rule: "词尾「う」段变同行「あ」段 + せる。（※尾音「う」变「わ」）", examples: ["書く → 書かせる (かかせる)", "買う → 買わせる (かわせる)"]),
                VerbRuleItem(group: "二类动词", rule: "去掉词尾的「る」 + させる。", examples: ["食べる → 食べさせる", "見る → 見させる"]),
                VerbRuleItem(group: "三类动词", rule: "特殊记忆。", examples: ["する → させる", "来る → 来させる (こさせる)"])
            ]
        ),
        VerbConjugationForm(
            id: 13, prefix: "13. ", title: "使役被动形",
            usage: "表示被迫做某事（“被逼着不得不做……”），是使役形 + 被动形的结合。",
            tintColor: .secondary,
            rules: [
                VerbRuleItem(group: "一类动词", rule: "把「ない形」的「ない」去掉，换成「される」即可。（※词尾是「す」时只能加「させられる」）", examples: ["書く → 書かされる (被逼写)", "話す → 話させられる (特殊)"]),
                VerbRuleItem(group: "二类动词", rule: "去掉词尾的「る」 + させられる。", examples: ["食べる → 食べさせられる (被逼着吃)"]),
                VerbRuleItem(group: "三类动词", rule: "特殊记忆。", examples: ["する → させられる", "来る → 来させられる (こさせられる)"])
            ]
        )
    ]

    public var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 14) {
                verbClassificationIntroCard

                ForEach(forms) { form in
                    conjugationAccordionCard(form: form)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(Color.nemoGroupedBackground.ignoresSafeArea())
        .navigationTitle("动词活用手册")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            TtsSpeechService.shared.stop()
        }
    }

    private var verbClassificationIntroCard: some View {
        NemoCard(cornerRadius: 24, padding: 18) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "book.closed.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 28, height: 28)
                        .background(Color.blue)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                    Text("动词三大分类识别")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.primary)
                }

                Text("掌握日语动词 13 种活用变形前，先准确区分一类、二类与三类动词。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                verbGroupRow(badge: "1", title: "一类动词（五段动词）", desc: "非「る」结尾，或「る」前假名在 あ/う/お 段（例外词除外）。", color: .blue)
                verbGroupRow(badge: "2", title: "二类动词（一段动词）", desc: "词尾为「る」，且前一个音在 い 段或 え 段。", color: .green)
                verbGroupRow(badge: "3", title: "三类动词（不规则动词）", desc: "仅「する（动作性名词+する）」与「来る（くる）」。", color: .purple)

                VStack(alignment: .leading, spacing: 4) {
                    Label("高频例外一类动词避坑", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.red)
                    Text("帰る（かえる）、走る（はしる）、切る（きる）、知る（しる）、入る（はいる）虽形似二类，实属一类动词。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineSpacing(2)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.red.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }

    private func verbGroupRow(badge: String, title: String, desc: String, color: Color) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(badge)
                .font(.caption.weight(.black))
                .foregroundStyle(color)
                .frame(width: 24, height: 24)
                .background(color.opacity(0.14))
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.primary)
                Text(desc)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.nemoTertiaryGroupedBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func conjugationAccordionCard(form: VerbConjugationForm) -> some View {
        let isExpanded = expandedId == form.id

        return NemoCard(cornerRadius: 20, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                Button {
                    #if canImport(UIKit)
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    #endif
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
                        expandedId = isExpanded ? nil : form.id
                    }
                } label: {
                    HStack(spacing: 10) {
                        Text(form.prefix.trimmingCharacters(in: .whitespaces))
                            .font(.caption.weight(.black))
                            .foregroundStyle(form.tintColor)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(form.tintColor.opacity(0.14))
                            .clipShape(Capsule())

                        Text(form.title)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.primary)

                        Spacer()

                        Image(systemName: "chevron.down")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                            .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    }
                }
                .buttonStyle(.plain)

                if isExpanded {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(form.usage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineSpacing(3)

                        ForEach(form.rules) { rule in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(rule.group)
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(form.tintColor)

                                Text(rule.rule)
                                    .font(.footnote)
                                    .foregroundStyle(.primary)
                                    .lineSpacing(3)

                                ForEach(rule.examples, id: \.self) { ex in
                                    HStack {
                                        Text(ex)
                                            .font(.system(.caption, design: .serif, weight: .medium))
                                            .foregroundStyle(.secondary)
                                        Spacer()
                                        Image(systemName: "speaker.wave.1.fill")
                                            .font(.caption2)
                                            .foregroundStyle(.blue.opacity(0.75))
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Color.nemoGroupedBackground)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .onTapGesture {
                                        let spoken = ex.components(separatedBy: "(").first?.components(separatedBy: "→").last?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ex
                                        TtsSpeechService.shared.speak(text: spoken, language: "ja-JP")
                                    }
                                }
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.nemoTertiaryGroupedBackground)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
    }
}
