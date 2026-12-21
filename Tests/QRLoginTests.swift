import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import MijiaCore
import XCTest

final class QRLoginTests: XCTestCase {
    func testNativeLoginFlowWithSyntheticResponses() async throws {
        let transport = LoginFixture()
        let login = MiAccountLogin(transport: transport, redirectlessTransport: transport, region: "de")
        let ticket = try await login.start()

        XCTAssertEqual(ticket.loginURL.host, "account.xiaomi.com")
        XCTAssertEqual(ticket.timeout, 300)
        try assertScannable(ticket)

        let session = try await login.waitForScan(ticket)
        XCTAssertEqual(session.userId, "123")
        XCTAssertEqual(session.cUserId, "fixture-user")
        XCTAssertEqual(session.region, "cn")
        XCTAssertEqual(session.serviceToken, "fixture-token")
        let paths = await transport.paths
        XCTAssertEqual(paths, ["/longPolling/loginUrl", "/longPolling/fixture", "/sts"])
    }

    /// Obtains an unclaimed login ticket from Xiaomi. The test never scans the
    /// code, logs the ticket, or accesses a user's account or credentials.
    func testLiveNativeLoginTicket() async throws {
        guard ProcessInfo.processInfo.environment["MILIGHT_LIVE_LOGIN"] == "1" else {
            throw XCTSkip("Set TEST_RUNNER_MILIGHT_LIVE_LOGIN=1 to check the live login endpoint.")
        }
        let ticket = try await MiAccountLogin(region: "cn").start()
        XCTAssertTrue(MiAccountLogin.isTrustedXiaomiLoginRedirect(ticket.loginURL))
        XCTAssertTrue(MiAccountLogin.isTrustedXiaomiLoginRedirect(ticket.longPollURL))
        XCTAssertGreaterThan(ticket.timeout, 0)
        try assertScannable(ticket)
    }

    private func assertScannable(_ ticket: QRLoginTicket) throws {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(ticket.loginURL.absoluteString.utf8)
        let output = try XCTUnwrap(filter.outputImage)
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        let quietZone = CIImage(color: .white).cropped(to: scaled.extent.insetBy(dx: -32, dy: -32))
        let code = scaled.composited(over: quietZone)
        let detector = try XCTUnwrap(CIDetector(ofType: CIDetectorTypeQRCode, context: CIContext(),
                                              options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]))
        let result = detector.features(in: code).compactMap { ($0 as? CIQRCodeFeature)?.messageString }
        // Compare without logging a live QR ticket on failure.
        XCTAssertTrue(result.contains(ticket.loginURL.absoluteString), "QR payload must round-trip through a QR decoder")
    }
}

private actor LoginFixture: MiHTTPTransport {
    private(set) var paths: [String] = []

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let url = try XCTUnwrap(request.url)
        paths.append(url.path)
        let status: Int
        let headers: [String: String]
        let body: String
        switch url.path {
        case "/longPolling/loginUrl":
            status = 200
            headers = [:]
            body = #"""
            &&&START&&&{"qr":"https://account.xiaomi.com/qr/fixture","loginUrl":"https://account.xiaomi.com/login/fixture","lp":"https://account.xiaomi.com/longPolling/fixture","timeout":300}
            """#
        case "/longPolling/fixture":
            status = 200
            headers = [:]
            body = #"""
            &&&START&&&{"userId":123,"cUserId":"fixture-user","ssecurity":"fixture-security","location":"https://sts.api.io.mi.com/sts?p_idc=China"}
            """#
        case "/sts":
            status = 200
            headers = ["Set-Cookie": "serviceToken=fixture-token; Path=/; Secure; Max-Age=3600"]
            body = ""
        default:
            throw URLError(.unsupportedURL)
        }
        let response = try XCTUnwrap(HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers))
        return (Data(body.utf8), response)
    }
}
