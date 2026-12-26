import PotterheadCore
import SwiftUI

struct RootView: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        ZStack {
            CinemaTheme.obsidian.ignoresSafeArea()

            switch env.auth.state {
            case .checking:
                LoadingView(message: "در حال اتصال به دنیای جادوگری...", accent: env.accentColor)
            case .signedOut:
                LoginView()
                    .transition(.opacity)
            case .signedIn:
                MainShellView()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: env.auth.isAuthenticated)
        .overlay {
            if let request = env.activePlayback {
                PlayerScreen(request: request)
                    .environment(env)
                    .environment(\.layoutDirection, .rightToLeft)
                    .preferredColorScheme(.dark)
                    .transition(.opacity)
                    .zIndex(50)
            }
        }
        .animation(.easeInOut(duration: 0.22), value: env.activePlayback?.id)
        .sheet(isPresented: Binding(
            get: { env.showProfileSheet },
            set: { env.showProfileSheet = $0 }
        )) {
            ProfileSheetView()
                .environment(env)
                .environment(\.layoutDirection, .rightToLeft)
                .preferredColorScheme(.dark)
        }
    }
}
