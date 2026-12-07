import SwiftUI
import TexthyperKit

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.isSignedIn {
            MainSplitView()
        } else {
            SignInView()
        }
    }
}
