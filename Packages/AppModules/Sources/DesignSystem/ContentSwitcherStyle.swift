import SwiftUI

extension View {
    /// Segmented picker on iOS 26, the tabs style where the system provides it.
    @ViewBuilder
    public func contentSwitcherStyle() -> some View {
        // `.tabs` does not exist in the iOS 26 SDK, which CI still builds with (TD-003).
        #if compiler(>=6.4)
            if #available(iOS 27.0, macOS 27.0, *) {
                pickerStyle(.tabs)
            } else {
                pickerStyle(.segmented)
            }
        #else
            pickerStyle(.segmented)
        #endif
    }
}
