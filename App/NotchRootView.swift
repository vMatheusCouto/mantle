import MantleCore
import MantleWindow
import SwiftUI

struct NotchRootView: View {
    let model: NotchModel

    var body: some View {
        NotchSurface(model: model) {
            EmptyView()
        } expanded: {
            ContentUnavailableView("No Activities", systemImage: "rectangle.topthird.inset.filled")
        }
    }
}
