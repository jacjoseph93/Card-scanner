#if os(Linux)
import UIKit

/// Apple's text reader does not exist on Linux, so pictures read as nothing there.
enum TextRecognizer {
    static func identify(_ image: CGImage, matcher: CardMatcher) -> (read: CardRead, match: CardMatch)? { nil }
}
#endif
