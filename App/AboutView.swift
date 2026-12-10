// SPDX-License-Identifier: GPL-2.0-or-later
import SwiftUI

struct AboutView: View {
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Rotor Pal is a companion for VoiceOver users on iPad and iPhone. Practise gestures and keyboard commands with haptics, jump into Settings and your own shortcuts, keep a written record of your setup, and compare voices side by side.")
                } header: { Text("Rotor Pal").heading() }
                Section {
                    Text("Apps can't change VoiceOver's settings or read them, so Rotor Pal works alongside VoiceOver rather than inside it.")
                    Text("Practice pads use direct interaction. Edge gestures and VO keyboard commands stay with VoiceOver and the system.")
                    Text("Links into Settings pages are unofficial and may open the top of Settings instead.")
                    Text("iPads have no Taptic Engine. Haptics play on iPhone, or on a connected game controller with rumble.")
                    Text("Siri voices aren't available to apps. Enhanced and Premium system voices, Personal Voice and voices from apps like eSpeak NG are.")
                } header: { Text("What iOS allows").heading() }
                Section {
                    Text("Copyright 2026 Charlie Smith. Free software under the GNU General Public License, version 2 or any later version. It comes with no warranty. VoiceOver and Siri are trademarks of Apple Inc. Rotor Pal isn't made or endorsed by Apple.")
                } header: { Text("Licence").heading() }
                Section {
                    Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                }
            }
            .navigationTitle("About")
        }
    }
}
