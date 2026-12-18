import MantleCore
import MantleWindow
import SwiftUI

struct NotchRootView: View {
    let model: NotchModel
    let registry: ModuleRegistry

    var body: some View {
        NotchSurface(model: model) {
            CompactActivityView(registry: registry, model: model)
        } expanded: {
            ExpandedPanelView(registry: registry)
        }
        .onChange(of: registry.activeModule != nil, initial: true) { _, isActive in
            model.setHasActivity(isActive)
        }
    }
}
