import SwiftUI
import UIKit

@main
struct VastraApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var store = Store.shared
    @StateObject private var router = Router.shared
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(router)
                .environment(\.theme, Theme(store.palette))
                .preferredColorScheme(.dark)
                .tint(Theme(store.palette).accent)
                .onOpenURL { url in router.open(url) }
                .onChange(of: phase) { p in
                    if Diag.enabled { Diag.log("phase \(p == .active ? "active" : p == .inactive ? "inactive" : "background") footprint=\(Diag.footprintMB()) MB") }
                    if p != .active { store.saveNow() }
                    if p == .active { store.tagPending() }
                }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        Pref.register()
        Diag.setup()
        return true
    }
}

enum MainTab: String {
    case mirror, wardrobe, ask, me
}

/// `zoom`: opened from its own picture, which grows into the screen (iPhone 18 build).
enum Route: Hashable {
    case check(UUID, zoom: Bool = false)
    case item(UUID, zoom: Bool = false)
    case ask(UUID)
}

/// A look from an occasion, to be checked in the mirror.
struct PendingLook: Equatable {
    var askID: UUID
    var look: Look
    var occasion: String
}

/// Which screen is up.
@MainActor
final class Router: ObservableObject {
    static let shared = Router()
    @Published var tab: MainTab = .mirror
    @Published var mirrorPath: [Route] = []
    @Published var wardrobePath: [Route] = []
    @Published var askPath: [Route] = []
    @Published var mePath: [Route] = []
    @Published var category: Category = .upper
    @Published var showAdd = false
    @Published var pendingLook: PendingLook?
    /// Test hooks: scroll the screen in front to a named place; open every folded part.
    @Published var scrollTarget: String?
    @Published var expandAll = false

    func open(_ url: URL) {
        guard url.scheme == "vastra" else { return }
        if url.host == "_diag" { Diag.handle(url); return }
        switch url.host ?? "" {
        case "wardrobe": tab = .wardrobe
        case "ask": tab = .ask
        case "me": tab = .me
        default: tab = .mirror
        }
    }

    func show(_ route: Route) {
        switch route {
        case .check:
            tab = .mirror
            mirrorPath = [route]
        case .item:
            tab = .wardrobe
            wardrobePath = [route]
        case .ask:
            tab = .ask
            askPath = [route]
        }
    }

    /// Opens a screen on top of the tab in front.
    func push(_ route: Route) {
        switch tab {
        case .mirror: mirrorPath.append(route)
        case .wardrobe: wardrobePath.append(route)
        case .ask: askPath.append(route)
        case .me: mePath.append(route)
        }
    }

    /// Scrolls the screen in front to a named place (again, too, for the same place).
    func scroll(to target: String) {
        scrollTarget = nil
        DispatchQueue.main.async { self.scrollTarget = target }
    }

    /// "Check me in this": the mirror, ready for a photo of this look.
    func checkLook(_ look: Look, from ask: AskSession) {
        pendingLook = PendingLook(askID: ask.id, look: look, occasion: ask.occasion)
        mirrorPath = []
        tab = .mirror
    }
}

struct RootView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @Environment(\.theme) private var t
    @Namespace private var zoom

    var body: some View {
        TabView(selection: $router.tab) {
            NavigationStack(path: $router.mirrorPath) {
                MirrorView().navigationDestination(for: Route.self) { RouteView(route: $0) }
            }
            .tabItem { Label { Text("Mirror") } icon: { Image(uiImage: Glyph.mirror.image()) } }
            .tag(MainTab.mirror)

            NavigationStack(path: $router.wardrobePath) {
                WardrobeView().navigationDestination(for: Route.self) { RouteView(route: $0) }
            }
            .tabItem { Label { Text("Wardrobe") } icon: { Image(uiImage: Glyph.hanger.image()) } }
            .tag(MainTab.wardrobe)

            NavigationStack(path: $router.askPath) {
                AskView().navigationDestination(for: Route.self) { RouteView(route: $0) }
            }
            .tabItem { Label { Text("Ask") } icon: { Image(uiImage: Glyph.sparkle.image()) } }
            .tag(MainTab.ask)

            NavigationStack(path: $router.mePath) {
                MeView().navigationDestination(for: Route.self) { RouteView(route: $0) }
            }
            .tabItem { Label("Me", systemImage: "person.crop.circle") }
            .tag(MainTab.me)
        }
        #if IOS27
        // The bar shrinks out of the way while a page is read, and comes back on the way up.
        .tabBarMinimizeBehavior(.onScrollDown)
        #endif
        .environment(\.zoomSpace, zoom)
        .overlay {
            // A soft fade under the status bar, so content scrolled up does not run into the clock.
            GeometryReader { g in
                LinearGradient(stops: [.init(color: t.bg.opacity(0.9), location: 0),
                                       .init(color: t.bg.opacity(0.7), location: 0.55),
                                       .init(color: t.bg.opacity(0), location: 1)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: g.safeAreaInsets.top + 10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
        .overlay(alignment: .bottom) {
            if let toast = store.toast {
                ToastView(toast: toast)
                    .padding(.bottom, 100)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.86), value: store.toast)
        .task(id: store.toast?.id) {
            guard store.toast != nil else { return }
            do {
                try await Task.sleep(nanoseconds: 2_600_000_000)
                store.toast = nil
            } catch {}
        }
        .sheet(isPresented: $router.showAdd) {
            AddItemsSheet()
                .environmentObject(store)
                .environmentObject(router)
                .environment(\.theme, t)
        }
    }
}

struct RouteView: View {
    @EnvironmentObject private var store: Store
    let route: Route

    var body: some View {
        switch route {
        case let .check(id, zoom): CheckView(id: id).modifier(ZoomedScreen(id: zoom ? id : nil))
        case let .item(id, zoom): ItemView(id: id, start: store.item(id)).modifier(ZoomedScreen(id: zoom ? id : nil))
        case let .ask(id): AskDetailView(id: id)
        }
    }
}
