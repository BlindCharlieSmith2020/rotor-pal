// Rotor Pal - practise screen reader gestures, keep notes on your setup, and test voices.
// Copyright (C) 2026 Charlie Smith
// SPDX-License-Identifier: GPL-2.0-or-later
//
// This program is free software; you can redistribute it and/or modify it under the terms of the
// GNU General Public License as published by the Free Software Foundation; either version 2 of the
// License, or (at your option) any later version. See the COPYING file for details.

import SwiftUI

@main
struct RotorPalApp: App {
    @StateObject private var backupStore = BackupStore()
    @StateObject private var voiceLab = VoiceLab()
    @StateObject private var shortcutStore = ShortcutStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(backupStore)
                .environmentObject(voiceLab)
                .environmentObject(shortcutStore)
                .environmentObject(Haptics.shared)
        }
    }
}

struct ContentView: View {
    @SceneStorage("selectedTab") private var tab = "trainer"

    var body: some View {
        TabView(selection: $tab) {
            TrainerHomeView()
                .tabItem { Label("Trainer", systemImage: "hand.tap") }
                .tag("trainer")
            QuickSettingsView()
                .tabItem { Label("Quick", systemImage: "bolt") }
                .tag("quick")
            BackupHomeView()
                .tabItem { Label("My Setup", systemImage: "list.bullet.clipboard") }
                .tag("backup")
            VoiceTesterView()
                .tabItem { Label("Voices", systemImage: "waveform") }
                .tag("voices")
            AboutView()
                .tabItem { Label("About", systemImage: "info.circle") }
                .tag("about")
        }
    }
}
