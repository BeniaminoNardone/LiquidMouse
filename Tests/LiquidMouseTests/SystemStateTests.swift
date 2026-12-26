import CoreGraphics
import Testing
@testable import LiquidMouse

struct SystemStateTests {
    @Test func recognizesTheVisibleLoupeWithoutLookingAtWindowTitles() {
        let owner = kCGWindowOwnerName as String
        let alpha = kCGWindowAlpha as String
        #expect(SystemState.usesColorSampler("com.apple.appkit.xpc.ColorSampler"))
        #expect(!SystemState.usesColorSampler("com.example.ColorSamplerEditor"))
        #expect(SystemState.isColorSamplerWindow([owner: "ColorSampler", alpha: 1.0]))
        #expect(!SystemState.isColorSamplerWindow([owner: "ColorSampler", alpha: 0.0]))
        #expect(!SystemState.isColorSamplerWindow([owner: "Editor", kCGWindowName as String: "ColorSampler"]))
        #expect(!SystemState.isColorSamplerWindow([:]))
    }

    @Test func recognizesGameCategoriesWithoutGuessingFromNamesOrFullscreen() {
        #expect(SystemState.isGame(category: "public.app-category.games"))
        #expect(SystemState.isGame(category: "public.app-category.action-games"))
        #expect(SystemState.isGame(category: "public.app-category.role-playing-games"))
        #expect(!SystemState.isGame(category: "public.app-category.entertainment"))
        #expect(!SystemState.isGame(category: "public.app-category.developer-tools"))
        #expect(!SystemState.isGame(category: "games"))
        #expect(!SystemState.isGame(category: "some.other.action-games"))
        #expect(!SystemState.isGame(category: nil))
    }
}
