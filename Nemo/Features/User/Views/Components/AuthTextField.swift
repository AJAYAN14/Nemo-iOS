import SwiftUI

/// 原生质感认证专用输入框组件
public struct AuthTextField: View {
    @Binding public var text: String
    public var placeholder: String
    public var systemImage: String
    public var isSecure: Bool
    public var isPasswordVisible: Binding<Bool>?
    public var isError: Bool
    public var isEnabled: Bool
    public var keyboardType: UIKeyboardType
    public var textContentType: UITextContentType?
    public var submitLabel: SubmitLabel
    public var onSubmit: (() -> Void)?

    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var isFocused: Bool

    public init(
        text: Binding<String>,
        placeholder: String,
        systemImage: String,
        isSecure: Bool = false,
        isPasswordVisible: Binding<Bool>? = nil,
        isError: Bool = false,
        isEnabled: Bool = true,
        keyboardType: UIKeyboardType = .default,
        textContentType: UITextContentType? = nil,
        submitLabel: SubmitLabel = .done,
        onSubmit: (() -> Void)? = nil
    ) {
        self._text = text
        self.placeholder = placeholder
        self.systemImage = systemImage
        self.isSecure = isSecure
        self.isPasswordVisible = isPasswordVisible
        self.isError = isError
        self.isEnabled = isEnabled
        self.keyboardType = keyboardType
        self.textContentType = textContentType
        self.submitLabel = submitLabel
        self.onSubmit = onSubmit
    }

    private var isDark: Bool {
        colorScheme == .dark
    }

    private var containerBackground: Color {
        isDark ? .nemoAuthFieldDark : .nemoSecondaryGroupedBackground
    }

    private var borderColor: Color {
        if isError {
            return Color.red.opacity(0.85)
        }
        if isFocused {
            return isDark ? .nemoAuthGlassTintDark : .nemoAuthGlassTintLight
        }
        return isDark ? Color.white.opacity(0.10) : Color.primary.opacity(0.10)
    }

    private var iconColor: Color {
        if isError {
            return .red
        }
        if isFocused {
            return isDark ? .nemoAuthGlassTintDark : .nemoAuthGlassTintLight
        }
        return .secondary
    }

    public var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(iconColor)
                .frame(width: 22)

            Group {
                if isSecure && !(isPasswordVisible?.wrappedValue ?? false) {
                    SecureField(placeholder, text: $text)
                } else {
                    TextField(placeholder, text: $text)
                }
            }
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(.primary)
            .keyboardType(keyboardType)
            .textContentType(textContentType)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled(true)
            .submitLabel(submitLabel)
            .disabled(!isEnabled)
            .focused($isFocused)
            .onSubmit {
                onSubmit?()
            }

            if let passwordVisible = isPasswordVisible {
                Button {
                    passwordVisible.wrappedValue.toggle()
                } label: {
                    Image(systemName: passwordVisible.wrappedValue ? "eye.slash.fill" : "eye.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .disabled(!isEnabled)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
        .background(containerBackground)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(borderColor, lineWidth: isFocused || isError ? 1.5 : 1.0)
        )
        .shadow(
            color: isDark ? Color.black.opacity(0.28) : Color.black.opacity(0.04),
            radius: 10,
            x: 0,
            y: 3
        )
        .opacity(isEnabled ? 1.0 : 0.6)
    }
}
