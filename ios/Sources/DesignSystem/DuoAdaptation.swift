import SwiftUI

#if canImport(SwiftUICore, _version: 8.0.85)
/// Latches the system-chrome variant as soon as iOS reports a vertical bar
/// (`toolbarVerticalEdge != nil`). On every other iPhone the environment stays
/// nil for the whole session, so the original custom UI is preserved.
@available(iOS 27.1, *)
struct DuoChromeGate<Legacy: View, SystemChrome: View>: View {
    @Environment(\.toolbarVerticalEdge) private var verticalBarEdge
    @State private var systemChromeEnabled = false

    @ViewBuilder let legacy: () -> Legacy
    @ViewBuilder let systemChrome: () -> SystemChrome

    var body: some View {
        Group {
            if systemChromeEnabled {
                systemChrome()
            } else {
                legacy()
            }
        }
        .onAppear {
            if verticalBarEdge != nil { systemChromeEnabled = true }
        }
        .onChange(of: verticalBarEdge) { _, newEdge in
            if newEdge != nil { systemChromeEnabled = true }
        }
    }
}

enum DuoRootTab: Hashable {
    case simple
    case pro(ProTab)
    case more
}

@available(iOS 27.1, *)
struct DuoSystemChromeRoot: View {
    @Bindable var store: F50Store
    let showDualBootConfirm: Binding<Bool>

    private var selection: Binding<DuoRootTab> {
        Binding(
            get: {
                guard store.isAdvancedMode else { return .simple }
                switch store.activeProTab {
                case .overview, .proxy, .network:
                    return .pro(store.activeProTab)
                case .sms, .system:
                    return .more
                }
            },
            set: { newValue in
                switch newValue {
                case .simple:
                    if store.isAdvancedMode {
                        withAnimation(.snappy(duration: 0.22)) {
                            store.isAdvancedMode = false
                        }
                    }
                case .pro(let tab):
                    enterAdvancedIfNeeded(refreshProxy: tab != .proxy || store.activeProTab == .proxy)
                    store.selectProTab(tab)
                case .more:
                    enterAdvancedIfNeeded()
                    if store.activeProTab != .sms && store.activeProTab != .system {
                        store.selectProTab(.sms)
                    }
                }
            }
        )
    }

    private func enterAdvancedIfNeeded(refreshProxy: Bool = true) {
        guard !store.isAdvancedMode else { return }
        withAnimation(.snappy(duration: 0.22)) {
            store.isAdvancedMode = true
        }
        if refreshProxy && store.connectionState == .connected {
            Task { await store.refreshProxies() }
        }
    }

    var body: some View {
        // Five top-level tabs keep every entry visible in the Duo vertical rail.
        // SMS and System share the "更多" tab with a system segmented picker.
        TabView(selection: selection) {
            Tab("极简", systemImage: "house.fill", value: DuoRootTab.simple, role: .prominent) {
                NavigationStack {
                    SimpleBossView(store: store)
                        .duoSystemNavigationChrome(store: store, showDualBootConfirm: showDualBootConfirm)
                }
            }

            Tab(ProTab.overview.shortTitle, systemImage: ProTab.overview.sfSymbol, value: DuoRootTab.pro(.overview)) {
                NavigationStack {
                    ProWorkspaceView(store: store, tab: .overview)
                        .duoSystemNavigationChrome(store: store, showDualBootConfirm: showDualBootConfirm)
                }
            }

            Tab(ProTab.proxy.shortTitle, systemImage: ProTab.proxy.sfSymbol, value: DuoRootTab.pro(.proxy)) {
                NavigationStack {
                    ProWorkspaceView(store: store, tab: .proxy)
                        .duoSystemNavigationChrome(store: store, showDualBootConfirm: showDualBootConfirm)
                }
            }

            Tab(ProTab.network.shortTitle, systemImage: ProTab.network.sfSymbol, value: DuoRootTab.pro(.network)) {
                NavigationStack {
                    ProWorkspaceView(store: store, tab: .network)
                        .duoSystemNavigationChrome(store: store, showDualBootConfirm: showDualBootConfirm)
                }
            }

            Tab("更多", systemImage: "ellipsis.circle.fill", value: DuoRootTab.more) {
                NavigationStack {
                    DuoWorkspace(store: store) {
                        DuoMoreTab(store: store)
                    }
                    .duoSystemNavigationChrome(store: store, showDualBootConfirm: showDualBootConfirm)
                }
            }
        }
    }
}

@available(iOS 27.1, *)
struct DuoWorkspace<Content: View>: View {
    let store: F50Store
    @ViewBuilder let content: () -> Content

    var body: some View {
        ArrangementView {
            content()
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
        } secondary: {
            ScrollView(showsIndicators: false) {
                ProDuoCompanionView(store: store)
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                    .padding(.bottom, 96)
            }
        }
        .arrangementViewStyle(.split.axes(.horizontal))
        .frame(maxWidth: .infinity)
    }
}

@available(iOS 27.1, *)
struct DuoMoreTab: View {
    @Bindable var store: F50Store

    private var subSelection: Binding<ProTab> {
        Binding(
            get: { store.activeProTab == .system ? .system : .sms },
            set: { store.selectProTab($0) }
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("短信与系统", selection: subSelection) {
                Label("短信", systemImage: "message.fill").tag(ProTab.sms)
                Label("系统", systemImage: "switch.2").tag(ProTab.system)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

            Group {
                switch subSelection.wrappedValue {
                case .system:
                    ProSystemTab(store: store)
                default:
                    ProSMSTab(store: store)
                }
            }
        }
    }
}

@available(iOS 27.1, *)
extension View {
    /// Every bar item carries both a title and an SF Symbol so iOS can present
    /// it compactly in the iPhone Duo vertical bar and still name it in overflow.
    func duoSystemNavigationChrome(store: F50Store, showDualBootConfirm: Binding<Bool>) -> some View {
        self
            .navigationTitle("F50 Pro")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarVerticalCompressionBehavior(.prefersTabBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        store.hapticSelectionTrigger += 1
                        store.showConnectSheet = true
                    } label: {
                        Label("连接", systemImage: "wifi.router.fill")
                    }
                }
                .visibilityPriority(.high)

                if !store.isAdvancedMode {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            store.hapticSelectionTrigger += 1
                            store.showSmartImportSheet = true
                        } label: {
                            Label("导入代理配置", systemImage: "square.and.arrow.down")
                        }
                    }
                }

                if store.snapshot.capabilities.supportsDualBoot {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            store.hapticSelectionTrigger += 1
                            showDualBootConfirm.wrappedValue = true
                        } label: {
                            Label("双系统", systemImage: "arrow.triangle.2.circlepath")
                        }
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        store.hapticSelectionTrigger += 1
                        store.showManualSheet = true
                    } label: {
                        Label("说明书", systemImage: "book.closed.fill")
                    }
                }
            }
    }
}
#endif
