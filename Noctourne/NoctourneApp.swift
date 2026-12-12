//
//  NoctourneApp.swift
//  Noctourne
//
//  Created by Adon Omeri on 17/5/2025.
//

import Defaults
import Luminare
import SwiftUI

@main
struct NoctourneApp: App {
	@NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

	init() {
		// Startup stuff here
	}

	var body: some Scene {
		Settings {
			// Add settings later
			Text("settings")
		}
	}
}
