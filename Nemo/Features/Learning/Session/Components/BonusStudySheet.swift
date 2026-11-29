import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// 今日加餐学习配置弹窗
public struct BonusStudySheet: View {
    @Environment(\.dismiss) private var dismiss

    public let unitTitle: String
    public let onConfirm: (Int, BonusStudyMode) -> Void

    @State private var selectedMode: BonusStudyMode
    @State private var selectedQuantity: Int
    @FocusState private var isInputFocused: Bool

    private let presets = [10, 20, 30, 40, 50, 100]

    public init(
        unitTitle: String = "词",
        initialQuantity: Int = 10,
        initialMode: BonusStudyMode = .reviewBacklog,
        onConfirm: @escaping (Int, BonusStudyMode) -> Void
    ) {
        self.unitTitle = unitTitle
        self.onConfirm = onConfirm
        _selectedQuantity = State(initialValue: min(max(initialQuantity, 1), 200))
        _selectedMode = State(initialValue: initialMode)
    }

    public var body: some View {
        NavigationStack {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 22) {
                    headerSection
                    modeSelectorSection
                    quantityStepperSection
                    presetsGridSection
                    confirmButtonSection
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
            .background(Color.nemoGroupedBackground.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        triggerHaptic()
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("关闭")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var headerSection: some View {
        VStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.orange.opacity(0.14))
                    .frame(width: 56, height: 56)

                Image(systemName: "bolt.fill")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(.orange)
            }

            Text("今日加餐")
                .font(.title2.weight(.bold))
                .foregroundStyle(.primary)

            Text("突破常规，设定追加练习目标")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.top, 4)
    }

    private var modeSelectorSection: some View {
        Picker("加餐模式", selection: $selectedMode) {
            Text("消化积压").tag(BonusStudyMode.reviewBacklog)
            Text(unitTitle == "词" ? "学习新词" : "学习新语法").tag(BonusStudyMode.newItems)
        }
        .pickerStyle(.segmented)
        .onChange(of: selectedMode) { _, _ in
            triggerHaptic()
        }
    }

    private var quantityStepperSection: some View {
        NemoCard(cornerRadius: 20, padding: 16) {
            HStack(spacing: 16) {
                Button {
                    if selectedQuantity > 1 {
                        selectedQuantity -= 1
                        triggerHaptic()
                    }
                } label: {
                    Image(systemName: "minus")
                        .font(.headline.weight(.bold))
                        .frame(width: 44, height: 44)
                        .background(Color.nemoTertiaryGroupedBackground)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(selectedQuantity <= 1)

                Spacer()

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    TextField("数量", value: $selectedQuantity, format: .number)
                        .keyboardType(.numberPad)
                        .focused($isInputFocused)
                        .multilineTextAlignment(.center)
                        .font(.system(size: 40, weight: .heavy, design: .rounded))
                        .frame(width: 96)
                        .onChange(of: selectedQuantity) { _, newVal in
                            let clamped = min(max(newVal, 1), 200)
                            if clamped != newVal {
                                selectedQuantity = clamped
                            }
                        }

                    Text(unitTitle)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    if selectedQuantity < 200 {
                        selectedQuantity += 1
                        triggerHaptic()
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.headline.weight(.bold))
                        .frame(width: 44, height: 44)
                        .background(Color.nemoTertiaryGroupedBackground)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(selectedQuantity >= 200)
            }
        }
    }

    private var presetsGridSection: some View {
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3),
            spacing: 10
        ) {
            ForEach(presets, id: \.self) { preset in
                let isSelected = selectedQuantity == preset
                Button {
                    selectedQuantity = preset
                    isInputFocused = false
                    triggerHaptic()
                } label: {
                    Text("\(preset) 项")
                        .font(.subheadline.weight(isSelected ? .bold : .medium))
                        .foregroundStyle(isSelected ? Color.white : .primary)
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .background(isSelected ? Color.orange : Color.nemoSecondaryGroupedBackground)
                        .clipShape(Capsule())
                        .overlay(
                            Capsule()
                                .strokeBorder(
                                    isSelected ? Color.clear : Color.primary.opacity(0.1),
                                    lineWidth: 1
                                )
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var confirmButtonSection: some View {
        Button {
            triggerHaptic()
            let finalCount = min(max(selectedQuantity, 1), 200)
            onConfirm(finalCount, selectedMode)
            dismiss()
        } label: {
            HStack(spacing: 6) {
                Text("开始挑战")
                    .font(.headline.weight(.bold))
                Image(systemName: "arrow.right")
                    .font(.subheadline.weight(.bold))
            }
            .frame(maxWidth: .infinity, minHeight: 50)
        }
        .nemoPrimaryActionButtonStyle()
        .nemoCapsuleButtonBorderShape()
        .tint(.orange)
        .padding(.top, 4)
    }

    private func triggerHaptic() {
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }
}

#Preview("Bonus Study Sheet") {
    BonusStudySheet(unitTitle: "词") { _, _ in }
}
