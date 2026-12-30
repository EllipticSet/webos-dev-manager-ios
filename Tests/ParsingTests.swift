import Citadel
import Foundation
import Testing
import UIKit

@testable import Dev_Manager

struct SSHKeyLoaderTests {
  @Test(arguments: [TestKeys.aes128, TestKeys.des3, TestKeys.pkcs8enc, TestKeys.ed25519Encrypted])
  func encryptedKeysOpenWithPassphrase(key: String) throws {
    try SSHKeyLoader.validate(key: key, passphrase: "ABC123")
  }

  @Test(arguments: [TestKeys.rsa, TestKeys.pkcs8])
  func plainKeysOpenWithoutPassphrase(key: String) throws {
    try SSHKeyLoader.validate(key: key, passphrase: nil)
  }

  @Test(arguments: [TestKeys.aes128, TestKeys.des3, TestKeys.pkcs8enc, TestKeys.ed25519Encrypted])
  func encryptedKeysReportMissingPassphrase(key: String) {
    #expect {
      try SSHKeyLoader.validate(key: key, passphrase: nil)
    } throws: { error in
      if case DeviceError.passphraseRequired = error { return true }
      return false
    }
  }

  @Test(arguments: [TestKeys.aes128, TestKeys.pkcs8enc, TestKeys.ed25519Encrypted])
  func wrongPassphraseIsReported(key: String) {
    #expect {
      try SSHKeyLoader.validate(key: key, passphrase: "WRONG9")
    } throws: { error in
      if case DeviceError.wrongPassphrase = error { return true }
      return false
    }
  }

  @Test func garbageIsRejected() {
    #expect(throws: DeviceError.self) {
      try SSHKeyLoader.validate(key: "<html>not a key</html>", passphrase: "x")
    }
  }
}

struct VersionTests {
  @Test func comparesVersions() throws {
    #expect(try #require(PackageVersion("1.2.3.4")) > #require(PackageVersion("1.2.3.3")))
    #expect(try #require(PackageVersion("1.10.0")) > #require(PackageVersion("1.9.9")))
    #expect(try #require(PackageVersion("1.0.0-beta")) < #require(PackageVersion("1.0.0")))
    #expect(PackageVersion("not.a.version") == nil)
  }

  @Test(arguments: [
    (">=4.0.0", "5.1.0", true), (">=4.0.0", "3.9.0", false), ("<6", "5.9.0", true),
    (">=4 <6", "6.0.0", false), ("4.x || 6.x", "6.2.0", true), ("^4.1.0", "5.0.0", false),
    ("~4.1.0", "4.1.9", true), ("4", "5.0.0", false),
  ])
  func evaluatesRanges(range: String, version: String, expected: Bool) throws {
    #expect(VersionRange(range).contains(try #require(PackageVersion(version))) == expected)
  }

  @Test func detectsUpdates() {
    let manifest = PackageManifest(id: "a", version: "1.2.0", ipkUrl: "x")
    #expect(manifest.hasUpdate(over: "1.1.9"))
    #expect(!manifest.hasUpdate(over: "1.2.0"))
    #expect(!manifest.hasUpdate(over: nil))
  }
}

struct RepositoryTests {
  @Test func decodesPageWithRootVariants() throws {
    let json = """
      {"paging":{"page":1,"count":2,"maxPage":3,"itemsTotal":50},"packages":[
      {"id":"a","title":"A","iconUri":"icons/a.png","manifest":{"id":"a","version":"1.0.0","ipkUrl":"u","rootRequired":true,"ipkHash":{"sha256":"h"}},
       "requirements":{"webosRelease":">=5","deviceSoC":["!m16"]}},
      {"id":"b","title":"B","manifest":{"id":"b","version":"1.0.0","ipkUrl":"u","rootRequired":"optional"}}]}
      """
    let page = try JSONDecoder().decode(RepositoryPage.self, from: Data(json.utf8))
    let first = page.packages[0].resolved(against: URL(string: "https://repo.webosbrew.org/api/apps.json")!)
    #expect(first.iconUri == "https://repo.webosbrew.org/api/icons/a.png")
    #expect(first.manifest?.rootRequired == .required)
    #expect(page.packages[1].manifest?.rootRequired == .optional)
    let reasons = first.incompatibilities(
      with: DeviceDetails(osVersion: "4.9.0", socName: "m16"),
      homebrew: HomebrewConfiguration(root: false))
    #expect(reasons == [.release, .soc, .root])
  }

  @Test func resolvesRelativeAddresses() throws {
    let json = """
      {"packages":[{"id":"a","title":"A","manifestUrl":"a/manifest.json"},
      {"id":"b","title":"B","manifest":{"id":"b","version":"1.0.0","ipkUrl":"b_1.0.0_all.ipk"}}]}
      """
    let page = try JSONDecoder().decode(RepositoryPage.self, from: Data(json.utf8))
    let base = URL(string: "https://example.com/repo/apps.json")!
    let items = page.packages.map { $0.resolved(against: base) }
    #expect(items[0].manifestUrl == "https://example.com/repo/a/manifest.json")
    #expect(items[1].manifest?.ipkUrl == "https://example.com/repo/b_1.0.0_all.ipk")
    let absolute = PackageManifest(id: "c", version: "1", ipkUrl: "https://cdn.example.com/c.ipk")
    #expect(absolute.resolved(against: base).ipkUrl == "https://cdn.example.com/c.ipk")
  }

  @Test func findsNextPages() throws {
    let source = RepositorySource.nonFree
    let numbered = try JSONDecoder().decode(
      RepositoryPage.self,
      from: Data(#"{"paging":{"page":1,"maxPage":3},"packages":[]}"#.utf8))
    #expect(
      numbered.nextURL(after: source.url, in: source)?.absoluteString
        == "https://repo.webosbrew.org/api/non-free/apps/2.json")
    let linked = try JSONDecoder().decode(
      RepositoryPage.self,
      from: Data(#"{"paging":{"page":2,"maxPage":3,"nextUrl":"3.json"},"packages":[]}"#.utf8))
    let second = URL(string: "https://repo.webosbrew.org/api/non-free/apps/2.json")!
    #expect(
      linked.nextURL(after: second, in: source)?.absoluteString
        == "https://repo.webosbrew.org/api/non-free/apps/3.json")
    let single = try JSONDecoder().decode(
      RepositoryPage.self, from: Data(#"{"packages":[{"id":"a","title":"A"}]}"#.utf8))
    #expect(single.packages.count == 1)
    #expect(single.nextURL(after: source.url, in: source) == nil)
  }

  @Test(arguments: [
    ("https://example.com/api/apps.json", "https://example.com/api/apps.json"),
    ("  example.com/repo/  ", "https://example.com/repo/apps.json"),
    ("http://192.168.1.2:8000", "http://192.168.1.2:8000/apps.json"),
  ])
  func readsRepositoryAddresses(text: String, expected: String) {
    #expect(RepositorySource.customURL(from: text)?.absoluteString == expected)
  }

  @Test(arguments: ["", "ftp://example.com/apps.json", "https://"])
  func rejectsRepositoryAddresses(text: String) {
    #expect(RepositorySource.customURL(from: text) == nil)
  }

  @Test func mapsHomebrewSettings() {
    let configuration = HomebrewConfiguration(
      telnetDisabled: true, failsafe: false, sshdEnabled: true, blockUpdates: nil)
    #expect(configuration.isOn(.telnet) == false)
    #expect(configuration.isOn(.sshServer) == true)
    #expect(configuration.isOn(.blockSystemUpdates) == nil)
    #expect(HomebrewSetting.telnet.flag(isOn: true) == false)
    #expect(HomebrewSetting.failsafeMode.flag(isOn: true) == true)
  }
}

struct DeviceOutputTests {
  @Test func parsesListing() {
    let output = """
      total 8
      drwxr-xr-x    2 prisoner prisoner      4096 Jan  1 00:00 .
      drwxr-xr-x    2 root     root          4096 Jan  1 00:00 ..
      drwxr-xr-x    2 prisoner prisoner      4096 Jan  1 00:00 my apps
      -rw-r--r--    1 prisoner prisoner       123 Jan  1 00:00 a.txt
      lrwxrwxrwx    1 root     root             3 Jan  1 00:00 link -> a.txt
      """
    let files = RemoteFile.parseListing(output, directory: "/media")
    #expect(files.map(\.name) == ["my apps", "a.txt", "link"])
    #expect(files[0].isDirectory && files[0].path == "/media/my apps")
    #expect(files[1].size == 123)
    #expect(files[2].isLink && files[2].linkTarget == "a.txt")
  }

  @Test func quotesForShell() {
    #expect("it's".shellQuoted == #"'it'\''s'"#)
  }

  @Test func formatsMode() {
    #expect(RemoteFile.modeString(permissions: 0o040755) == "drwxr-xr-x")
    #expect(RemoteFile.modeString(permissions: 0o100644) == "-rw-r--r--")
  }

  @Test func parsesDf() {
    let info = StorageInfo.parse(df: "Filesystem 1K-blocks Used Available Use% Mounted\n/dev/x 1000 250 750 25% /media\n")
    #expect(info == StorageInfo(totalKilobytes: 1000, usedKilobytes: 250, availableKilobytes: 750))
  }

  @Test func parsesDevModeRemaining() {
    #expect(DevModeStatus(remaining: "120:30:15").remainingInterval == 433815)
    #expect(DevModeStatus(remaining: "soon").remainingInterval == nil)
  }

  @Test func namesCrashReports() {
    let file = RemoteFile(
      name: "x\u{01}usr\u{01}palm\u{01}applications\u{01}com.app\u{01}bin\u{01}main____main.123.456.gz",
      path: "/c/f", kind: .file)
    let report = CrashReport(file: file)
    #expect(report.title == "com.app (123)")
    #expect(report.summary == "main")
    let unknown = CrashReport(file: RemoteFile(name: "weird", path: "/c/g", kind: .file))
    #expect(unknown.title == String(localized: "Unknown crash"))
  }

  @Test func splitsLinesAcrossChunks() {
    var splitter = LineSplitter()
    #expect(splitter.append(Data("ab".utf8)).isEmpty)
    #expect(splitter.append(Data("c\nde\nf".utf8)) == ["abc", "de"])
    #expect(splitter.finish() == "f")
  }

  @Test func parsesLogs() throws {
    let line = #"2024-01-02T03:04:05.123456Z [12.5] user.err proc [1:2] ctx MSG {"a":{"b":"}"}} hello"#
    let entry = try #require(LogEntry.parsePmLog(line))
    #expect(entry.level == .err && entry.process == "proc" && entry.message == "hello")
    let dmesg = try #require(LogEntry.parseDmesg("kern  :warn  : [   1.5] usb: found"))
    #expect(dmesg.level == .warning && dmesg.context == "usb" && dmesg.message == "found")
  }

  @Test func foldsLunaCalls() {
    var builder = LunaCallBuilder()
    builder.add(line: #"{"type":"call","transport":"TX","token":5,"senderUniqueName":"s","sender":"com.a","destination":"com.b","methodCategory":"/x","method":"go","payload":{"k":1}}"#)
    builder.add(line: #"{"type":"return","transport":"TX","replyToken":5,"destinationUniqueName":"s","payload":{"ok":true}}"#)
    #expect(builder.calls.count == 1)
    #expect(builder.calls[0].messages.map(\.type) == ["call", "return"])
  }

  @Test func recognisesInstallerResponses() throws {
    #expect(try DeviceService.isFinished(appInstallResponse: ["details": ["state": "installed"]], expected: /installed/.ignoresCase()))
    #expect(try !DeviceService.isFinished(appInstallResponse: ["details": ["state": "installing"]], expected: /installed/.ignoresCase()))
    #expect(throws: DeviceError.self) {
      try DeviceService.isFinished(appInstallResponse: ["details": ["state": "FAILED", "reason": "FAILED_IPKG_INSTALL", "errorCode": -5]], expected: /installed/.ignoresCase())
    }
  }

  @Test func renewalScriptHasNoKey() {
    let script = RenewalScript.make(deviceName: "TV", token: "abc123")
    #expect(script.contains("sessionToken=$SESSION_TOKEN"))
    #expect(!script.contains("PRIVATE KEY"))
  }
}

struct IPKFileTests {
  private func copy(name: String, content: String) async throws -> URL? {
    let file = try TemporaryFiles.makeURL(named: name)
    defer { TemporaryFiles.remove(file) }
    try Data(content.utf8).write(to: file)
    return try await IPKFile.temporaryCopy(of: file)
  }

  @Test(arguments: ["app.ipk", "APP.IPK", "app.ipk.zip", "app.ipk.bin", "app"])
  func packagesAreCopied(name: String) async throws {
    let content = "!<arch>\ndebian-binary"
    let copy = try #require(try await copy(name: name, content: content))
    defer { TemporaryFiles.remove(copy) }
    // The original is gone by now, so the copy doesn't depend on it.
    #expect(try Data(contentsOf: copy) == Data(content.utf8))
  }

  @Test func extensionIsEnough() async throws {
    let copy = try #require(try await copy(name: "app.Ipk", content: ""))
    TemporaryFiles.remove(copy)
  }

  @Test(arguments: ["PK\u{3}\u{4}archive", "!<arch>", ""])
  func otherFilesAreRejected(content: String) async throws {
    #expect(try await copy(name: "app.zip", content: content) == nil)
  }

  @Test func missingFileIsReported() async {
    await #expect(throws: CocoaError.self) {
      try await IPKFile.temporaryCopy(of: URL(filePath: "/nonexistent/app.ipk"))
    }
  }
}

struct ChecksumTests {
  @Test func verifiesDownloads() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try Data("abc".utf8).write(to: url)
    defer { try? FileManager.default.removeItem(at: url) }
    let good = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
    try DeviceService.verify(fileAt: url, sha256: good)
    try DeviceService.verify(fileAt: url, sha256: good.uppercased())
    try DeviceService.verify(fileAt: url, sha256: nil)
    #expect(throws: DeviceError.self) { try DeviceService.verify(fileAt: url, sha256: "00") }
  }
}

struct CertificateTests {
  @Test(arguments: CertificateKind.allCases)
  func generatedKeysAreUsable(kind: CertificateKind) throws {
    let key = try SSHKeyGenerator.generate(kind, comment: "test")
    try SSHKeyLoader.validate(key: key, passphrase: nil)
    let line = try SSHKeyLoader.publicKeyLine(fromPrivateKey: key, passphrase: nil)
    #expect(line.hasPrefix(kind == .ed25519 ? "ssh-ed25519 AAAA" : "ssh-rsa AAAA"))
    let certificate = SSHCertificate(name: "t", typeName: kind.title, publicKey: line)
    #expect(certificate.fingerprint.hasPrefix("SHA256:"))
    #expect(certificate.installCommand.contains(line.shellQuoted))
  }

  @Test(arguments: [TestKeys.aes128, TestKeys.pkcs8enc, TestKeys.ed25519Encrypted])
  func publicKeyIsReadFromImportedKeys(key: String) throws {
    let line = try SSHKeyLoader.publicKeyLine(fromPrivateKey: key, passphrase: "ABC123")
    #expect(line.hasPrefix("ssh-"))
  }

}

struct PasscodeTests {
  @Test func recordOnlyMatchesItsPasscode() {
    let record = PasscodeRecord(passcode: "123456", rounds: 1000)
    #expect(record.matches("123456"))
    #expect(!record.matches("654321"))
    #expect(record.salt != PasscodeRecord(passcode: "123456", rounds: 1000).salt)
  }
}

struct DescriptionCacheTests {
  @Test func savesMeasuresAndClears() {
    let url = URL(string: "https://example.com/\(UUID().uuidString).html")!
    DescriptionCache.clear()
    #expect(DescriptionCache.read(for: url) == nil)
    #expect(DescriptionCache.size() == 0)
    DescriptionCache.write("<p>ciao</p>", for: url)
    #expect(DescriptionCache.read(for: url) == "<p>ciao</p>")
    #expect(DescriptionCache.size() == 11)
    DescriptionCache.clear()
    #expect(DescriptionCache.read(for: url) == nil)
    #expect(DescriptionCache.size() == 0)
  }
}

struct IconCacheTests {
  @Test func savesRefreshesOnceAndClears() throws {
    let png = try #require(
      UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { context in
        UIColor.red.setFill()
        context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
      }.pngData())
    let device = UUID()
    let key = IconCache.key(device: device, path: "/apps/a/icon.png")
    IconCache.clear()
    #expect(IconCache.image(for: key) == nil)
    #expect(IconCache.needsRefresh(key))
    #expect(IconCache.store(Data("not an image".utf8), for: key) == nil)
    #expect(IconCache.size() == 0)
    #expect(IconCache.store(png, for: key) != nil)
    #expect(!IconCache.needsRefresh(key))
    #expect(IconCache.image(for: key) != nil)
    #expect(IconCache.size() == Int64(png.count))
    // The same path on another TV is another icon.
    #expect(IconCache.image(for: IconCache.key(device: UUID(), path: "/apps/a/icon.png")) == nil)
    IconCache.clear()
    #expect(IconCache.image(for: key) == nil)
    #expect(IconCache.needsRefresh(key))
    #expect(IconCache.size() == 0)
  }
}

struct TimeoutTests {
  @Test func stalledOperationTimesOut() async {
    await #expect(throws: DeviceError.self) {
      try await withTimeout(seconds: 0.1) {
        try await Task.sleep(for: .seconds(30))
        return 1
      }
    }
  }

  @Test func activityPostponesTheTimeout() async throws {
    let value = try await withInactivityTimeout(seconds: 0.3) { touch in
      for _ in 0..<5 {
        try await Task.sleep(for: .milliseconds(100))
        touch()
      }
      return 7
    }
    #expect(value == 7)
  }

  /// The operation ignores cancellation, as NIO futures do, so only the caller can stop waiting.
  @Test func cancellingDoesNotWaitForTheOperation() async {
    let start = Date()
    let task = Task {
      try await withTimeout(seconds: 30) {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
          DispatchQueue.global().asyncAfter(deadline: .now() + 5) { continuation.resume() }
        }
      }
    }
    try? await Task.sleep(for: .milliseconds(50))
    task.cancel()
    await #expect(throws: CancellationError.self) { try await task.value }
    #expect(Date().timeIntervalSince(start) < 2)
  }
}

struct HostKeyTrialTests {
  @Test func keyIsSavedOnlyOnCommit() {
    let id = UUID()
    defer { TrustOnFirstUseValidator.forget(for: id) }
    TrustOnFirstUseValidator.remember("old", for: id)
    let trial = HostKeyTrial()
    trial.record("new")
    #expect(TrustOnFirstUseValidator.knownKey(for: id) == "old")
    trial.commit(for: id)
    #expect(TrustOnFirstUseValidator.knownKey(for: id) == "new")
  }
}

struct LunaCallLimitTests {
  @Test func oldCallsAreDroppedAndRepliesStillMatch() {
    var builder = LunaCallBuilder()
    for token in 0...2000 {
      builder.add(line: #"{"type":"call","token":\#(token),"senderUniqueName":"s","method":"go"}"#)
    }
    #expect(builder.calls.count == 1801)
    builder.add(line: #"{"type":"return","replyToken":2000,"destinationUniqueName":"s"}"#)
    #expect(builder.calls.last?.messages.count == 2)
    builder.add(line: #"{"type":"return","replyToken":0,"destinationUniqueName":"s"}"#)
    #expect(builder.calls.first?.messages.count == 1)
  }
}

struct BasicLineEditorTests {
  /// Types `keys` one at a time, as a keyboard does, and returns what reaches the shell.
  private func output(typing keys: String) -> String {
    var editor = BasicLineEditor()
    return keys.unicodeScalars.map { editor.handle(String($0).utf8).output }.joined()
  }

  @Test func deleteCorrectsTheLineBeforeItIsSent() {
    #expect(output(typing: "echo abX\u{7F}c\r") == "echo abc\n")
    #expect(output(typing: "perchè\u{7F}é\r") == "perché\n")
    #expect(output(typing: "\u{7F}\u{7F}ls\r") == "ls\n")
  }

  @Test func nothingIsSentBeforeReturn() {
    #expect(output(typing: "reboot") == "")
    #expect(output(typing: "reboot\u{03}ls\r") == "ls\n")
    #expect(output(typing: "reboot\u{15}ls\r") == "ls\n")
  }

  @Test func arrowsAreIgnoredAndPastedLinesAreAllSent() {
    var editor = BasicLineEditor()
    #expect(editor.handle("\u{1B}[A".utf8).output == "")
    let pasted = editor.handle("a\tb\nc\n".utf8)
    #expect(pasted.output == "a\tb\nc\n")
    #expect(pasted.echo == "a b\r\nc\r\n")
  }
}

struct ErrorMessageTests {
  private let signIn = DeviceError.message(for: CancellationError())

  /// These used to fall back to the message about signing in to the TV.
  @Test func networkAndFileErrorsDoNotBlameTheSignIn() {
    let codes: [URLError.Code] = [
      .notConnectedToInternet, .cannotFindHost, .timedOut, .networkConnectionLost,
    ]
    for code in codes { #expect(DeviceError.message(for: URLError(code)) != signIn) }
    #expect(DeviceError.message(for: CocoaError(.fileReadNoSuchFile)) != signIn)
  }

  @Test func onlyErrorsAFullDiskCausesSuggestFreeingSpace() {
    let fullDisk = DeviceError.message(for: SFTPStatusCode.failure)
    for code in [14, 15] as [UInt32] {
      #expect(DeviceError.message(for: SFTPStatusCode(code)) == fullDisk)
    }
    // Among them, 11 is a file that already exists and 20 an invalid name.
    let others: [SFTPStatusCode] = [
      .unsupportedOperation, .badMessage, .permissionDenied, .noSuchFile, .init(11), .init(20),
    ]
    for code in others { #expect(DeviceError.message(for: code) != fullDisk) }
  }
}

struct DevModeStatusTests {
  @Test func expirationStaysPut() {
    let checked = Date(timeIntervalSince1970: 1000)
    let status = DevModeStatus(remaining: "01:00:30", checked: checked)
    #expect(status.expiration == Date(timeIntervalSince1970: 4630))
    #expect(DevModeStatus(remaining: "soon", checked: checked).expiration == nil)
  }
}

@Suite struct CommandOutputTests {
  @Test func onlySilentSuccessIsUnanswered() {
    #expect(CommandOutput(stdout: Data(), stderr: Data(), status: 0).isUnanswered)
    #expect(!CommandOutput(stdout: Data("{}".utf8), stderr: Data(), status: 0).isUnanswered)
    #expect(!CommandOutput(stdout: Data(), stderr: Data("denied".utf8), status: 0).isUnanswered)
    #expect(!CommandOutput(stdout: Data(), stderr: Data(), status: 1).isUnanswered)
  }

  @Test func failedCommandThrows() throws {
    let failed = CommandOutput(stdout: Data(), stderr: Data("missing\n".utf8), status: 1)
    #expect(throws: DeviceError.self) { try failed.checked("cat file") }
    let fine = CommandOutput(stdout: Data("ok".utf8), stderr: Data(), status: 0)
    #expect(try fine.checked("cat file").text == "ok")
  }
}
