//
//  UDIDProfileServer.swift
//  Feather
//
//  Created by Assistant on 07.09.2025.
//

import Foundation
import Vapor
import UIKit
import NIOSSL
import NIOTLS

final class UDIDProfileServer {
    static let shared = UDIDProfileServer()
    private var app: Application?
    private var port: Int = Int.random(in: 30000...40000)
    private let routePath = "/udid.mobileconfig"
    private let submitPath = "/udid"
    private let donePath = "/done"
    private var bgTask: UIBackgroundTaskIdentifier = .invalid
    
    private init() {}
    
    func startIfNeeded() throws -> URL {
        if app == nil {
            try start()
        }
        _beginBackground()
        let scheme = _hasTLS() ? "https" : "http"
        return URL(string: "\(scheme)://127.0.0.1:\(port)\(routePath)")!
    }
    
    func stop() {
        app?.server.shutdown()
        app?.shutdown()
        app = nil
        _endBackground()
    }
    
    private func start() throws {
        let application = Application(ServerInstaller.env)
        application.threadPool = .init(numberOfThreads: 1)
        application.http.server.configuration.hostname = "127.0.0.1"
        application.http.server.configuration.address = .hostname("127.0.0.1", port: port)
        application.http.server.configuration.port = port
        application.routes.defaultMaxBodySize = "8mb"
        application.routes.caseInsensitive = false
        if let tls = _tlsConfiguration() {
            application.http.server.configuration.tlsConfiguration = tls
        }
        
        application.get("*") { req in
            if req.url.path == self.routePath {
                let data = self._buildMobileconfigData()
                var headers = HTTPHeaders()
                headers.add(name: .contentType, value: "application/x-apple-aspen-config")
                headers.add(name: .contentDisposition, value: "attachment; filename=feather_udid.mobileconfig")
                return Response(status: .ok, version: req.version, headers: headers, body: .init(data: data))
            } else if req.url.path == self.donePath {
                let comps = URLComponents(string: req.url.string)
                let udid = comps?.queryItems?.first(where: { $0.name.lowercased() == "value" || $0.name.lowercased() == "udid" })?.value ?? ""
                let callback = "esignpro://udid?value=" + (udid.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? udid)
                let html = """
                <html><head><meta charset=\"utf-8\">
                <meta http-equiv=\"refresh\" content=\"0;url=\(callback)\" />
                <script>setTimeout(function(){window.location=\"\(callback)\"}, 50);</script>
                </head><body>
                <p>已获取 UDID，正在返回应用...</p>
                <p><a href=\"\(callback)\">若未自动跳转，请点此返回 Feather</a></p>
                </body></html>
                """
                var headers = HTTPHeaders()
                headers.replaceOrAdd(name: .contentType, value: "text/html; charset=utf-8")
                DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
                    self._endBackground()
                }
                return Response(status: .ok, headers: headers, body: .init(string: html))
            } else {
                return Response(status: .notFound)
            }
        }

        application.on(.POST, "*") { req in
            guard req.url.path == self.submitPath else { return Response(status: .notFound) }
            let bodyData = Data(buffer: req.body.data ?? .init())
            guard
                let plist = try? PropertyListSerialization.propertyList(from: bodyData, options: [], format: nil) as? [String: Any]
            else {
                return Response(status: .badRequest, body: .init(string: "Bad plist"))
            }

            let udid = (plist["UDID"] as? String)
                ?? (plist["UDIDHash"] as? String)
                ?? ""

            guard !udid.isEmpty else {
                return Response(status: .badRequest, body: .init(string: "No UDID"))
            }

            // 301 到本地 /done 页面，由该页面再跳转到自定义 Scheme，兼容性更好
            var headers = HTTPHeaders()
            let scheme = self._hasTLS() ? "https" : "http"
            let doneURL = "\(scheme)://127.0.0.1:\(self.port)\(self.donePath)?value=" + (udid.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? udid)
            headers.add(name: .location, value: doneURL)
            return Response(status: .movedPermanently, headers: headers)
        }
        
        try application.server.start()
        self.app = application
    }
    
    private func _buildMobileconfigData() -> Data {
        // 使用自己的后端服务地址
        let serviceURL = "https://sgin.0210.net/api/public/udid-receive"
        
        let payloadUUID = UUID().uuidString
        let serviceUUID = UUID().uuidString
        
        let serviceDict: [String: Any] = [
            "URL": serviceURL,
            "DeviceAttributes": ["UDID", "IMEI", "ICCID", "VERSION", "PRODUCT", "SERIAL"]
        ]
        
        let mobileconfig: [String: Any] = [
            "PayloadContent": serviceDict,
            "PayloadDisplayName": "Feather UDID Helper",
            "PayloadDescription": "仅用于回传设备 UDID 等标识信息。",
            "PayloadOrganization": "Feather",
            "PayloadIdentifier": "com.feather.udid",
            "PayloadRemovalDisallowed": false,
            "PayloadType": "Configuration",
            "PayloadUUID": payloadUUID,
            "PayloadVersion": 1
        ]
        
        return (try? PropertyListSerialization.data(fromPropertyList: mobileconfig, format: .xml, options: 0)) ?? Data()
    }

    private func _beginBackground() {
        guard bgTask == .invalid else { return }
        bgTask = UIApplication.shared.beginBackgroundTask(withName: "Feather.UDIDProfileService") { [weak self] in
            self?._endBackground()
        }
    }
    
    private func _endBackground() {
        guard bgTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(bgTask)
        bgTask = .invalid
    }
    
    private func _hasTLS() -> Bool {
        // 与安装服务器保持一致：固定明文 HTTP。
        // 自签证书的 HTTPS 会被 Safari/WKWebView 拒绝，导致描述文件页面打不开。
        false
    }

    private func _tlsConfiguration() -> TLSConfiguration? {
        guard
            let crt = ServerInstaller.getUrl("server", ext: "crt"),
            let pem = ServerInstaller.getUrl("server", ext: "pem")
        else { return nil }
        do {
            let certs = try NIOSSLCertificate.fromPEMFile(crt.path)
            return try TLSConfiguration.makeServerConfiguration(
                certificateChain: certs.map { .certificate($0) },
                privateKey: .privateKey(try NIOSSLPrivateKey(file: pem.path, format: .pem))
            )
        } catch {
            return nil
        }
    }
}


