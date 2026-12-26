import Foundation

/// Recognizes packages picked from Files and copies them where they stay readable.
enum IPKFile {
  /// The start of an ar archive, the format of an IPK.
  private static let magic = Data("!<arch>\n".utf8)

  /// Whether the file is a package by its name or, for one renamed by the app it was saved from,
  /// such as "app.ipk.zip", by its content.
  static func isPackage(_ url: URL) throws -> Bool {
    if url.pathExtension.lowercased() == "ipk" { return true }
    let handle = try FileHandle(forReadingFrom: url)
    defer { try? handle.close() }
    return try handle.read(upToCount: magic.count) == magic
  }

  /// Copies a file chosen in a file panel to a temporary file, to be removed with `TemporaryFiles`,
  /// or returns nil if it isn't a package.
  static func temporaryCopy(of url: URL) throws -> URL? {
    let didAccess = url.startAccessingSecurityScopedResource()
    defer { if didAccess { url.stopAccessingSecurityScopedResource() } }
    guard try isPackage(url) else { return nil }
    let copy = try TemporaryFiles.makeURL(named: url.lastPathComponent)
    do {
      try FileManager.default.copyItem(at: url, to: copy)
    } catch {
      TemporaryFiles.remove(copy)
      throw error
    }
    return copy
  }
}
