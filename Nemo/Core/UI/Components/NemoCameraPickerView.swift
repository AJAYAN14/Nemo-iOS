import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// 系统原生相机拍照选择器桥接视图
public struct NemoCameraPickerView: View {
    private let onImageCaptured: (Data) -> Void
    private let onUnavailable: () -> Void
    private let onCancel: () -> Void

    /// 初始化系统相机选择器
    /// - Parameters:
    ///   - onImageCaptured: 拍摄完成并输出 JPEG 数据回调
    ///   - onUnavailable: 当前设备不支持相机时回调
    ///   - onCancel: 用户取消拍摄时回调
    public init(
        onImageCaptured: @escaping (Data) -> Void,
        onUnavailable: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.onImageCaptured = onImageCaptured
        self.onUnavailable = onUnavailable
        self.onCancel = onCancel
    }

    public var body: some View {
        #if canImport(UIKit)
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            CameraPickerRepresentable(
                onImageCaptured: onImageCaptured,
                onCancel: onCancel
            )
            .ignoresSafeArea()
        } else {
            Color.clear
                .onAppear {
                    onUnavailable()
                }
        }
        #else
        Color.clear
            .onAppear {
                onUnavailable()
            }
        #endif
    }
}

#if canImport(UIKit)
private struct CameraPickerRepresentable: UIViewControllerRepresentable {
    let onImageCaptured: (Data) -> Void
    let onCancel: () -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.allowsEditing = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onImageCaptured: onImageCaptured, onCancel: onCancel)
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onImageCaptured: (Data) -> Void
        let onCancel: () -> Void

        init(onImageCaptured: @escaping (Data) -> Void, onCancel: @escaping () -> Void) {
            self.onImageCaptured = onImageCaptured
            self.onCancel = onCancel
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            let selectedImage = (info[.editedImage] as? UIImage) ?? (info[.originalImage] as? UIImage)
            if let image = selectedImage, let jpegData = image.jpegData(compressionQuality: 0.85) {
                onImageCaptured(jpegData)
            } else {
                onCancel()
            }
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onCancel()
        }
    }
}
#endif
