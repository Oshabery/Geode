import XCTest
@testable import Geode

/// アプリの自動検出の宣言（LSApplicationQueriesSchemes）と内蔵の辞書
final class AppCatalogTests: XCTestCase {
    func testDeclaredSchemesFitTheLimitAndExistInTheCatalog() throws {
        let declared = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "LSApplicationQueriesSchemes") as? [String])
        XCTAssertFalse(declared.isEmpty)
        XCTAssertLessThanOrEqual(declared.count, 25, "iOS 27 の SDK から最大 25 件")
        XCTAssertEqual(Set(declared).count, declared.count, "重複なし")
        let known = Set(AppCatalog.all.filter { !$0.system }.compactMap { URL(string: $0.scheme)?.scheme })
        for scheme in declared { XCTAssertTrue(known.contains(scheme), "\(scheme) が辞書に無い") }
    }

    /// 以前の版で登録したユーザー辞書（confirmed と link が無い）も読める
    func testDecodesUserEntrySavedByOlderVersion() throws {
        let json = #"[{"name":"A","scheme":"a://","symbol":"app","system":false}]"#
        let apps = try JSONDecoder().decode([CatalogApp].self, from: Data(json.utf8))
        XCTAssertEqual(apps, [CatalogApp(name: "A", scheme: "a://")])
    }

    func testFallbackLinkOnlyForAppsThatHaveOne() {
        XCTAssertEqual(AppCatalog.fallbackLink(for: "aibo://")?.absoluteString, "https://claude.ai/messages")
        // エンドフィールドは endfieldjp://（以前の辞書では endfield://）。どちらで置いてあっても公式のリンクを試す
        XCTAssertEqual(AppCatalog.scheme(forBundleId: "com.gryphline.endfield.ios"), "endfieldjp://")
        for tried in ["endfield://", "endfieldjp://", "EndfieldJP://", "endfieldjp:", "endfieldjp", " endfield:// "] {
            XCTAssertEqual(AppCatalog.fallbackLink(for: tried)?.absoluteString, "https://endfield.gryphline.com/u-link/")
        }
        XCTAssertNil(AppCatalog.fallbackLink(for: "endfield://share/1"), "パス付きは対象にしない")
        XCTAssertNil(AppCatalog.fallbackLink(for: "line://"))
        XCTAssertNil(AppCatalog.fallbackLink(for: ""))
    }

    func testCatalogIdsAreUnique() {
        XCTAssertEqual(Set(AppCatalog.all.map(\.id)).count, AppCatalog.all.count)
        for app in AppCatalog.all where app.scheme.isEmpty { XCTAssertNotNil(app.bundleId, app.name) }
    }
}

final class HSBColorTests: XCTestCase {
    func testParsesCommaSeparatedCode() {
        let color = HSBColor(rawValue: "210, 80, 95")
        XCTAssertEqual(color, HSBColor(h: 210, s: 80, b: 95))
    }

    func testRejectsIncompleteCode() {
        XCTAssertNil(HSBColor(rawValue: "210, 80"))
        XCTAssertNil(HSBColor(rawValue: ""))
    }

    func testClampsOutOfRangeValues() {
        let color = HSBColor(h: 400, s: -5, b: 120)
        XCTAssertEqual(color.h, 360)
        XCTAssertEqual(color.s, 0)
        XCTAssertEqual(color.b, 100)
    }
}

final class DirectActionTests: XCTestCase {
    private func action(_ id: String) -> DirectAction {
        (DirectAction.switches + DirectAction.others).first { $0.id == id }!
    }

    func testPhoneNumberKeepsOnlyDialableCharacters() {
        XCTAssertEqual(action("call").makeURL("090-1234 5678"), "tel:09012345678")
        XCTAssertNil(action("call").makeURL("abc"))
    }

    func testWebAddressGetsHTTPSWhenSchemeMissing() {
        XCTAssertEqual(action("web").makeURL("example.com"), "https://example.com")
        XCTAssertEqual(action("web").makeURL("http://example.com"), "http://example.com")
    }

    func testCopyTextRoundTripsThroughTheURL() throws {
        let raw = try XCTUnwrap(action("copy").makeURL("こんにちは & さようなら"))
        let url = try XCTUnwrap(URL(string: raw))
        XCTAssertEqual(SystemActions.directKind(url), .copy)
        let text = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "text" }?.value
        XCTAssertEqual(text, "こんにちは & さようなら")
    }

    func testEmptyInputGivesNoURL() {
        XCTAssertNil(action("copy").makeURL("   "))
        XCTAssertNil(action("route").makeURL(""))
    }

    func testSwitchActionsAreRecognisedFromTheirURL() {
        XCTAssertEqual(SystemActions.directKind("geode://torch"), .torch)
        XCTAssertTrue(DirectKind.torch.isSwitch)
        XCTAssertFalse(DirectKind.musicNext.isSwitch)
    }

    func testWidgetAndShortcutCallbacksAreNotActions() throws {
        XCTAssertFalse(SystemActions.isGeodeActionURL(try XCTUnwrap(URL(string: "geode://run?id=1"))))
        XCTAssertFalse(SystemActions.isGeodeActionURL(try XCTUnwrap(URL(string: "geode://"))))
        XCTAssertFalse(SystemActions.isGeodeActionURL(try XCTUnwrap(URL(string: "geode://shortcut-error"))))
    }

    func testShortcutURLEncodesTheNameAndReturnsToGeode() throws {
        let raw = SystemActions.shortcutURL("Geode Wi-Fi")
        let items = try XCTUnwrap(URLComponents(string: raw)?.queryItems)
        XCTAssertEqual(items.first { $0.name == "name" }?.value, "Geode Wi-Fi")
        XCTAssertEqual(items.first { $0.name == "x-success" }?.value, "geode://")
    }
}

final class StorageTests: XCTestCase {
    /// UI テストの起動引数が無いときは、本来の保存先を使う（実データの場所を変えていないこと）
    func testUsesTheRealContainerWithoutTheUITestFlag() {
        XCTAssertFalse(SharedStorage.isUITesting)
        XCTAssertEqual(SharedStorage.container, SharedStorage.appContainer)
    }
}
