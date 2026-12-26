//
//  StatusViewModel.swift
//  Feather
//
//  Created by samara on 24.04.2025.
//

import Foundation
import Combine
import IDeviceSwift

extension InstallerStatusViewModel {
	var statusImage: String {
		switch status {
		case .none: "archivebox.fill"
		case .ready: "app.gift"
		case .sendingManifest, .sendingPayload: "paperplane.fill"
		case .installing: "square.and.arrow.down"
		case .completed: "app.badge.checkmark"
		case .broken: "exclamationmark.triangle.fill"
		}
	}
	
	var statusLabel: String {
		switch status {
		case .none: return String.localized("Packaging")
		case .ready: return String.localized("Ready")
		case .sendingManifest: return String.localized("Sending Manifest")
		case .sendingPayload: 
			if uploadProgress > 0 {
				return "\(String.localized("Installing")) \(Int(uploadProgress * 100))%"
			} else {
				return String.localized("Installing")
			}
		case .installing: return String.localized("Installing")
		case .completed: return String.localized("Completed")
		case .broken: return String.localized("Error")
		}
	}
}
