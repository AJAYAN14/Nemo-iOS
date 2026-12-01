import SwiftUI

/// 验证码单字符渲染配置
public struct AuthCaptchaChar: Sendable {
    public let character: Character
    public let color: Color
    public let rotationDegrees: Double
    public let scale: CGFloat
}

/// 验证码干扰线配置
public struct AuthCaptchaLine: Sendable {
    public let startXRatio: CGFloat
    public let startYRatio: CGFloat
    public let endXRatio: CGFloat
    public let endYRatio: CGFloat
    public let strokeWidth: CGFloat
    public let color: Color
}

/// 验证码干扰噪点配置
public struct AuthCaptchaDot: Sendable {
    public let xRatio: CGFloat
    public let yRatio: CGFloat
    public let radius: CGFloat
    public let color: Color
}

/// 算术安全验证码完整数据模型
public struct AuthCaptchaData: Sendable {
    public let equationText: String
    public let answer: String
    public let chars: [AuthCaptchaChar]
    public let lines: [AuthCaptchaLine]
    public let dots: [AuthCaptchaDot]
}

/// 算术验证码生成器（支持加、减、乘、整除四则运算）
public enum AuthCaptchaGenerator {
    private static let darkColors: [Color] = [
        .blue.opacity(0.85), .mint, .pink, .yellow, .purple.opacity(0.85), .cyan, .green
    ]
    private static let lightColors: [Color] = [
        .blue, .teal, .pink, .orange, .purple, .indigo, .green
    ]

    public static func generate(isDark: Bool) -> AuthCaptchaData {
        let operatorType = Int.random(in: 0..<4)
        let num1: Int
        let op: Character
        let num2: Int
        let answer: Int

        switch operatorType {
        case 0:
            let a = Int.random(in: 2...25)
            let b = Int.random(in: 2...25)
            num1 = a
            op = "+"
            num2 = b
            answer = a + b
        case 1:
            let a = Int.random(in: 6...30)
            let b = Int.random(in: 2..<a)
            num1 = a
            op = "-"
            num2 = b
            answer = a - b
        case 2:
            if Bool.random() {
                let a = Int.random(in: 2...9)
                let b = Int.random(in: 2...9)
                num1 = a
                op = "×"
                num2 = b
                answer = a * b
            } else {
                let a = Int.random(in: 11...19)
                let b = Int.random(in: 2...5)
                num1 = a
                op = "×"
                num2 = b
                answer = a * b
            }
        default:
            let b = Int.random(in: 2...9)
            let quotient = Int.random(in: 2...12)
            num1 = b * quotient
            op = "÷"
            num2 = b
            answer = quotient
        }

        let equation = "\(num1) \(op) \(num2) = ?"
        let palette = isDark ? darkColors : lightColors
        let noiseAlpha: Double = isDark ? 0.30 : 0.22

        let chars: [AuthCaptchaChar] = equation.map { ch in
            let color: Color
            switch ch {
            case "?":
                color = .red
            case "=":
                color = .orange
            case "+", "-", "×", "÷":
                color = .cyan
            default:
                color = palette.randomElement() ?? .blue
            }
            let rotation = (ch == " " || ch == "=") ? 0.0 : Double.random(in: -6.0...6.0)
            let scale: CGFloat = (ch == " ") ? 0.5 : CGFloat.random(in: 0.95...1.05)
            return AuthCaptchaChar(character: ch, color: color, rotationDegrees: rotation, scale: scale)
        }

        let lines: [AuthCaptchaLine] = (0..<3).map { _ in
            AuthCaptchaLine(
                startXRatio: CGFloat.random(in: 0...0.25),
                startYRatio: CGFloat.random(in: 0...1),
                endXRatio: CGFloat.random(in: 0.75...1.0),
                endYRatio: CGFloat.random(in: 0...1),
                strokeWidth: CGFloat.random(in: 1.5...2.5),
                color: (palette.randomElement() ?? .blue).opacity(noiseAlpha)
            )
        }

        let dots: [AuthCaptchaDot] = (0..<21).map { _ in
            AuthCaptchaDot(
                xRatio: CGFloat.random(in: 0...1),
                yRatio: CGFloat.random(in: 0...1),
                radius: CGFloat.random(in: 1.0...2.5),
                color: (palette.randomElement() ?? .blue).opacity(noiseAlpha)
            )
        }

        return AuthCaptchaData(
            equationText: equation,
            answer: String(answer),
            chars: chars,
            lines: lines,
            dots: dots
        )
    }
}

/// 图形算术验证码画布视图
public struct AuthCaptchaCanvasView: View {
    public let captchaData: AuthCaptchaData

    @Environment(\.colorScheme) private var colorScheme

    public init(captchaData: AuthCaptchaData) {
        self.captchaData = captchaData
    }

    public var body: some View {
        Canvas { context, size in
            let width = size.width
            let height = size.height

            for dot in captchaData.dots {
                let rect = CGRect(
                    x: dot.xRatio * width - dot.radius,
                    y: dot.yRatio * height - dot.radius,
                    width: dot.radius * 2,
                    height: dot.radius * 2
                )
                context.fill(Path(ellipseIn: rect), with: .color(dot.color))
            }

            for line in captchaData.lines {
                var path = Path()
                path.move(to: CGPoint(x: line.startXRatio * width, y: line.startYRatio * height))
                path.addLine(to: CGPoint(x: line.endXRatio * width, y: line.endYRatio * height))
                context.stroke(path, with: .color(line.color), lineWidth: line.strokeWidth)
            }

            let charCount = captchaData.chars.count
            guard charCount > 0 else { return }
            let cellWidth = width / CGFloat(charCount + 1)

            for (index, item) in captchaData.chars.enumerated() where item.character != " " {
                let centerX = cellWidth * (CGFloat(index) + 0.90)
                let centerY = height * 0.5
                let fontSize = (height * 0.52) * item.scale

                let text = Text(String(item.character))
                    .font(.system(size: fontSize, weight: .bold))
                    .foregroundStyle(item.color)

                context.drawLayer { layerContext in
                    layerContext.translateBy(x: centerX, y: centerY)
                    layerContext.rotate(by: .degrees(item.rotationDegrees))
                    layerContext.draw(text, at: .zero, anchor: .center)
                }
            }
        }
        .background(Color.nemoTertiaryGroupedBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    colorScheme == .dark ? Color.white.opacity(0.12) : Color.primary.opacity(0.10),
                    lineWidth: 1
                )
        )
    }
}

/// 通用防刷算术运算安全验证抽屉（支持注册验证与登录连续输错拦截）
public struct AuthCaptchaSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    public var title: String
    public var description: String
    public var confirmText: String
    public var onSuccess: () -> Void

    @State private var captchaData: AuthCaptchaData
    @State private var inputCode: String = ""
    @State private var errorMessage: String?

    public init(
        title: String = "安全验证",
        description: String = "请计算图中算术式的结果，输入答案完成验证：",
        confirmText: String = "确认",
        onSuccess: @escaping () -> Void
    ) {
        self.title = title
        self.description = description
        self.confirmText = confirmText
        self.onSuccess = onSuccess
        self._captchaData = State(initialValue: AuthCaptchaGenerator.generate(isDark: false))
    }

    public var body: some View {
        Form {
            Section {
                Text(description)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4))

                HStack(spacing: 10) {
                    AuthCaptchaCanvasView(captchaData: captchaData)
                        .frame(height: 56)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            refreshCaptcha()
                        }

                    Button {
                        refreshCaptcha()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 14, weight: .semibold))
                            Text("换一题")
                                .font(.system(size: 13, weight: .medium))
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 56)
                        .background(Color.nemoSecondaryGroupedBackground)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Color.accentColor.opacity(0.35), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.nemoPressable)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
            }

            Section {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.shield.fill")
                        .foregroundStyle(.secondary)
                    TextField("请输入运算结果", text: $inputCode)
                        .keyboardType(.numberPad)
                        .submitLabel(.done)
                        .onChange(of: inputCode) { _, newValue in
                            let filtered = String(newValue.filter(\.isNumber).prefix(5))
                            if filtered != newValue {
                                inputCode = filtered
                            }
                            if errorMessage != nil {
                                errorMessage = nil
                            }
                        }
                        .onSubmit {
                            submitVerification()
                        }
                }
            } footer: {
                if let errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }

            Section {
                NemoColoredGlassButton(
                    cornerRadius: 14,
                    height: 48,
                    action: submitVerification
                ) {
                    Text(confirmText)
                        .font(.headline)
                        .foregroundStyle(.white)
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
        }
        .nemoConfigurationFormSpacing()
        .nemoTopAppBarEffect()
        .nemoSheetContainer(title: title) {
            dismiss()
        }
        .onAppear {
            captchaData = AuthCaptchaGenerator.generate(isDark: colorScheme == .dark)
        }
    }

    private func refreshCaptcha() {
        captchaData = AuthCaptchaGenerator.generate(isDark: colorScheme == .dark)
        inputCode = ""
        errorMessage = nil
    }

    private func submitVerification() {
        let trimmed = inputCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = "请输入计算结果"
            return
        }
        if trimmed == captchaData.answer {
            errorMessage = nil
            dismiss()
            onSuccess()
        } else {
            errorMessage = "计算结果不正确，请重新计算"
            refreshCaptcha()
        }
    }
}
