//
//  ZsignHandler.swift
//  Feather
//
//  Created by samara on 17.04.2025.
//

import Foundation
import ZsignSwift
import UIKit

final class ZsignHandler {
	var hadError: Error?
	
	private var _appUrl: URL
	private var _options: Options
	private var _certificate: CertificatePair?
	private var _logManager: SigningLogManager?
	
	init(
		appUrl: URL,
		options: Options = OptionsManager.shared.options,
		cert: CertificatePair? = nil,
		logManager: SigningLogManager? = nil
	) {
		self._appUrl = appUrl
		self._options = options
		self._certificate = cert
		self._logManager = logManager
	}
	
	func disinject() async throws {
		guard !_options.disInjectionFiles.isEmpty else {
			return
		}
		
		let bundle = Bundle(url: _appUrl)
		let execPath = _appUrl.appendingPathComponent(bundle?.exec ?? "").relativePath
		
		if !Zsign.removeDylibs(appExecutable: execPath, using: _options.disInjectionFiles) {
			throw SigningFileHandlerError.disinjectFailed
		}
	}
	
	func sign() async throws {
		guard let cert = _certificate else {
			throw SigningFileHandlerError.missingCertifcate
		}

		_logManager?.addLog("开始签名应用...")
		_logManager?.addLog("应用路径: \(_appUrl.relativePath)")
		_logManager?.addLog("证书: \(cert.nickname ?? "Unknown")")
		let teamId = Storage.shared.getProvisionFileDecoded(for: cert)?.TeamIdentifier.first ?? "Unknown"
		_logManager?.addLog("Team ID: \(teamId)")

		// 捕获 stdout 输出
		let originalStdout = dup(STDOUT_FILENO)
		let pipe = Pipe()
		dup2(pipe.fileHandleForWriting.fileDescriptor, STDOUT_FILENO)
		
		// 异步读取输出
		Task {
			for try await line in pipe.fileHandleForReading.bytes.lines {
				await MainActor.run {
					self._logManager?.addLog(line.trimmingCharacters(in: .whitespacesAndNewlines))
				}
			}
		}

		let _ = Zsign.sign(
			appPath: _appUrl.relativePath,
			provisionPath: Storage.shared.getFile(.provision, from: cert)?.path ?? "",
			p12Path: Storage.shared.getFile(.certificate, from: cert)?.path ?? "",
			p12Password: cert.password ?? "",
			entitlementsPath: _options.appEntitlementsFile?.path ?? "",
			removeProvision: !_options.removeProvisioning,
			completion: { _, error in
				// 恢复原始 stdout
				dup2(originalStdout, STDOUT_FILENO)
				close(originalStdout)
				pipe.fileHandleForWriting.closeFile()
				
				if let error = error {
					self._logManager?.addLog("签名失败: \(error.localizedDescription)", isError: true)
					self.hadError = error
				} else {
					self._logManager?.addLog("签名完成")
				}
			}
		)
	}
	
	func adhocSign() async throws {
		_logManager?.addLog("开始 AdHoc 签名...")
		_logManager?.addLog("应用路径: \(_appUrl.relativePath)")
		
		// 捕获 stdout 输出
		let originalStdout = dup(STDOUT_FILENO)
		let pipe = Pipe()
		dup2(pipe.fileHandleForWriting.fileDescriptor, STDOUT_FILENO)
		
		// 异步读取输出
		Task {
			for try await line in pipe.fileHandleForReading.bytes.lines {
				await MainActor.run {
					self._logManager?.addLog(line.trimmingCharacters(in: .whitespacesAndNewlines))
				}
			}
		}
		
		let _ = Zsign.sign(
			appPath: _appUrl.relativePath,
			entitlementsPath: _options.appEntitlementsFile?.path ?? "",
			adhoc: true,
			removeProvision: !_options.removeProvisioning,
			completion: { _, error in
				// 恢复原始 stdout
				dup2(originalStdout, STDOUT_FILENO)
				close(originalStdout)
				pipe.fileHandleForWriting.closeFile()
				
				if let error = error {
					self._logManager?.addLog("AdHoc 签名失败: \(error.localizedDescription)", isError: true)
					self.hadError = error
				} else {
					self._logManager?.addLog("AdHoc 签名完成")
				}
			}
		)
	}
}
