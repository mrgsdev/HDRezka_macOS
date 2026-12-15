import SwiftUI

/// Settings → Детский режим.
struct ParentalSettingsView: View {
    var body: some View {
        Form {
            ParentalSection()
        }
        .formStyle(.grouped)
        // Taller than the section needs: the setup sheet cannot outgrow this window, and its PIN and
        // recovery code steps, with an error under them, take this much.
        .frame(width: 560, height: 320)
    }
}
