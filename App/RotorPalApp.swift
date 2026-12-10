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
    @ObservedObject private var commander = Commander.shared

    var body: some View {
        TabView(selection: $commander.selectedTab) {
            TrainerHomeView()
                .tabItem { Label("Trainer", systemImage: "hand.tap") }
                .tag(AppTab.trainer)
            QuickSettingsView()
                .tabItem { Label("Quick", systemImage: "bolt") }
                .tag(AppTab.quick)
            BackupHomeView()
                .tabItem { Label("My Setup", systemImage: "list.bullet.clipboard") }
                .tag(AppTab.backup)
            VoiceTesterView()
                .tabItem { Label("Voices", systemImage: "waveform") }
                .tag(AppTab.voices)
            AboutView()
                .tabItem { Label("About", systemImage: "info.circle") }
                .tag(AppTab.about)
        }
        .background(TrackpadProbe { input in commander.received(input) })
        .onAppear {
            commander.voiceLab = voiceLab
            commander.shortcutStore = shortcutStore
        }
    }

    @EnvironmentObject private var voiceLab: VoiceLab
    @EnvironmentObject private var shortcutStore: ShortcutStore
}
