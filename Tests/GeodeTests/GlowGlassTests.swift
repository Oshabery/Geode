import XCTest
import UIKit
@testable import Geode

/// グローのアイコンのガラスの厚みと、縁の屈折
final class GlowGlassTests: XCTestCase {
    func testBevelFollowsTheSetting() {
        XCTAssertEqual(GlowGlass.bevel(60, 0), 0)
        XCTAssertEqual(GlowGlass.bevel(60, GlowGlass.defaultLevel), 4.5, accuracy: 0.001)
        XCTAssertEqual(GlowGlass.bevel(60, 10), 9, accuracy: 0.001)
        XCTAssertEqual(GlowGlass.bevel(60, 99), 9, accuracy: 0.001, "範囲の外の値は端に収める")
    }

    func testOnlyTheEdgeIsBent() {
        let edge = GlowGlass.magnification(depth: 1, bevel: 4.5, size: 60)
        let half = GlowGlass.magnification(depth: 0.5, bevel: 4.5, size: 60)
        XCTAssertEqual(GlowGlass.magnification(depth: 0, bevel: 4.5, size: 60), 1, accuracy: 0.0001, "帯の内側では曲げない")
        XCTAssertGreaterThan(half, 1)
        XCTAssertGreaterThan(edge, half)
        XCTAssertLessThan(edge, 1.2)
    }

    @MainActor
    func testRefractedImageKeepsTheShownSizeAndIsReused() {
        // 正方形でない画像でも、表示の大きさの正方形になる
        let source = UIGraphicsImageRenderer(size: CGSize(width: 120, height: 80)).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 120, height: 80))
        }
        let file = "test-\(UUID().uuidString)"
        let bent = GlowGlass.refracted(source, file: file, size: 60, level: 5, scale: 2)
        XCTAssertEqual(bent.size, CGSize(width: 60, height: 60))
        XCTAssertEqual(bent.scale, 2)
        XCTAssertTrue(GlowGlass.refracted(source, file: file, size: 60, level: 5, scale: 2) === bent, "一度描いたら使い回す")
        XCTAssertTrue(GlowGlass.refracted(source, file: file, size: 60, level: 0, scale: 2) === source, "厚みなしは元の画像のまま")
    }
}
