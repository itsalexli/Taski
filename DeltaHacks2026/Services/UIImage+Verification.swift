import UIKit

extension UIImage {
    private static let verificationMaxSide: CGFloat = 1024
    private static let verificationJPEGQuality: CGFloat = 0.8

    /// Downscaled JPEG for AI verification, so the upload stays small.
    func verificationJPEGData() -> Data? {
        let maxSide = Self.verificationMaxSide
        let scale = min(maxSide / size.width, maxSide / size.height)
        let scaledSize = CGSize(width: size.width * scale, height: size.height * scale)
        let resized = UIGraphicsImageRenderer(size: scaledSize).image { _ in
            draw(in: CGRect(origin: .zero, size: scaledSize))
        }
        return resized.jpegData(compressionQuality: Self.verificationJPEGQuality)
    }
}
