//
//  AppDelegate.swift
//  Ponder
//
//  Created by Adon Omeri on 29/4/2025.
//

import Foundation
import Luminare
import SwiftUI

@MainActor
class AppDelegate: NSObject, NSApplicationDelegate {
	static var isActive: Bool = false

	func applicationDidFinishLaunching(_: Notification) {
		LuminareManager.open()
	}

	func applicationShouldTerminateAfterLastWindowClosed(_: NSApplication) -> Bool {
		LuminareManager.fullyClose()
		return false
	}

	func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows _: Bool) -> Bool {
		LuminareManager.open()
		return true
	}

	func applicationWillBecomeActive(_: Notification) {
		AppDelegate.isActive = true
	}

	func applicationWillResignActive(_: Notification) {
		AppDelegate.isActive = false
	}
}
