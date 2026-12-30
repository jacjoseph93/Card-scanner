#if os(Linux)
// Bare stand-ins for the few Apple types the list and scanning code touch, so that code can be tested without a Mac.
@_exported import Foundation

public final class CGImage: @unchecked Sendable { public init() {} }

public final class UIImage: @unchecked Sendable {
    public let size: CGSize
    public var cgImage: CGImage? { CGImage() }
    public init(size: CGSize) { self.size = size }
    public init?(contentsOfFile path: String) {
        guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { return nil }
        let n = text.split(separator: "x").compactMap { Double($0) }
        guard n.count == 2 else { return nil }
        size = CGSize(width: n[0], height: n[1])
    }
    public func jpegData(compressionQuality: CGFloat) -> Data? { Data("\(size.width)x\(size.height)".utf8) }
    public func draw(in rect: CGRect) {}
}

public final class UIGraphicsImageRendererFormat { public var scale: CGFloat = 1, opaque = false; public init() {} }
public final class UIGraphicsImageRendererContext { public func fill(_ rect: CGRect) {} }
public final class UIGraphicsImageRenderer {
    let size: CGSize
    public init(size: CGSize, format: UIGraphicsImageRendererFormat = .init()) { self.size = size }
    public func image(actions: (UIGraphicsImageRendererContext) -> Void) -> UIImage { actions(.init()); return UIImage(size: size) }
}

public final class UINotificationFeedbackGenerator {
    public enum FeedbackType { case success, warning, error }
    public init() {}
    public func notificationOccurred(_ type: FeedbackType) {}
}
#endif
