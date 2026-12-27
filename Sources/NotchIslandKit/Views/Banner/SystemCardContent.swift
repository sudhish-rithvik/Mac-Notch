import AppKit
import SwiftUI

/// The AirPods over macOS's card under the notch, the same way.
struct SystemAirPodsCovering: View {
    let info: AirPodsInfo

    @Environment(AppModel.self) private var model

    var body: some View {
        let notch = model.layout.notch
        LiquidAirPodsContent(info: info)
            .frame(width: SystemVolumeCard.Kind.airPods.size.width, height: SystemVolumeCard.Kind.airPods.size.height)
            .padding(.top, notch.height + 1 + SystemVolumeCard.Kind.airPods.top)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}
