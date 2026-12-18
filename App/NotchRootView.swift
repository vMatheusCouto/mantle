import MantleCore
import MantleDesign
import SwiftUI

struct NotchRootView: View {
    let geometry: NotchGeometry

    var body: some View {
        NotchShape()
            .fill(.black)
            .frame(width: geometry.notchRect.width, height: geometry.notchRect.height)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .allowsHitTesting(false)
    }
}
