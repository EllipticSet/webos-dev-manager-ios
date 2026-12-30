import SwiftUI

/// Continues the launch screen, with the logo in the same place, until the lock is up.
struct SplashView: View {
  var body: some View {
    ZStack {
      Color("LaunchBackground")
      Image("LaunchLogo")
        .accessibilityHidden(true)
    }
    .ignoresSafeArea()
  }
}
