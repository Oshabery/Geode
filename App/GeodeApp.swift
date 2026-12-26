import SwiftUI

@main
struct GeodeApp: App {
    @StateObject private var store = BoardStore()

    init() {
        WindowSizeLimit.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .modifier(TestWindowFrame())
                .environmentObject(store)
                .onOpenURL { store.handle($0) }   // ウィジェットからの geode://run?id=...
        }
    }
}

/// UI テスト用（-GeodeWindow 幅x高さ）: 画面の中央に、小さなウィンドウと同じ大きさで中身を描く。
/// シミュレータのテストからは iPad のウィンドウの大きさを変えられないため。普段は何もしない
private struct TestWindowFrame: ViewModifier {
    private static let size: CGSize? = {
        let arguments = CommandLine.arguments
        guard SharedStorage.isUITesting, let i = arguments.firstIndex(of: "-GeodeWindow"), i + 1 < arguments.count else { return nil }
        let parts = arguments[i + 1].split(separator: "x").compactMap { Double($0) }
        return parts.count == 2 ? CGSize(width: parts[0], height: parts[1]) : nil
    }()

    func body(content: Content) -> some View {
        if let size = Self.size {
            content
                .frame(width: size.width, height: size.height)
                .clipped()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { Color.gray.ignoresSafeArea() }
        } else {
            content
        }
    }
}
