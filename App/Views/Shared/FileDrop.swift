import SwiftUI
import UniformTypeIdentifiers

extension View {
  /// Accepts files dragged from another app, and highlights the view while they're over it. `action`
  /// gets temporary copies, to be removed with `TemporaryFiles`.
  func fileDrop(
    _ prompt: LocalizedStringKey, systemImage: String, action: @escaping ([URL]) -> Void
  ) -> some View {
    modifier(FileDrop(prompt: prompt, systemImage: systemImage, action: action))
  }
}

private struct FileDrop: ViewModifier {
  var prompt: LocalizedStringKey
  var systemImage: String
  var action: ([URL]) -> Void

  @Environment(OperationCenter.self) private var operations
  @State private var isTargeted = false

  func body(content: Content) -> some View {
    content
      .onDrop(of: [.data], isTargeted: $isTargeted) { providers in
        // A file dragged from this app's own list is already on the TV.
        let providers = providers.filter {
          !$0.hasItemConformingToTypeIdentifier(RemoteFile.dragIdentifier)
        }
        guard !providers.isEmpty else { return false }
        Task {
          var copies: [URL] = []
          do {
            for provider in providers { copies.append(try await provider.temporaryCopy()) }
            action(copies)
          } catch {
            copies.forEach(TemporaryFiles.remove)
            operations.failure = .init(
              title: String(localized: "Couldn't Open File"), message: DeviceError.message(for: error))
          }
        }
        return true
      }
      .overlay {
        if isTargeted {
          Label(prompt, systemImage: systemImage)
            .font(.headline)
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .glassEffect()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.tint.opacity(0.12), in: .rect(cornerRadius: 24))
            .overlay {
              RoundedRectangle(cornerRadius: 24).strokeBorder(.tint, lineWidth: 3)
            }
            .padding(8)
            .allowsHitTesting(false)
            .transition(.opacity)
        }
      }
      .animation(.smooth, value: isTargeted)
  }
}

extension NSItemProvider {
  fileprivate func temporaryCopy() async throws -> URL {
    try await withCheckedThrowingContinuation { continuation in
      _ = loadFileRepresentation(forTypeIdentifier: UTType.data.identifier) { url, error in
        // The file is only there until this returns.
        continuation.resume(
          with: Result {
            guard let url else { throw error ?? CocoaError(.fileReadUnknown) }
            let copy = try TemporaryFiles.makeURL(named: url.lastPathComponent)
            try FileManager.default.copyItem(at: url, to: copy)
            return copy
          })
      }
    }
  }
}

extension RemoteFile {
  /// Marks files dragged from this app, visible only to the app itself.
  static let dragIdentifier = "org.bg.devmanagerios.remote-file"

  /// Lets the file be dragged to another app, which downloads it from the TV when it's dropped.
  func itemProvider(download: @escaping @Sendable () async throws -> URL) -> NSItemProvider {
    let provider = NSItemProvider()
    provider.suggestedName = name
    let type = UTType(filenameExtension: (name as NSString).pathExtension, conformingTo: .data) ?? .data
    provider.registerFileRepresentation(
      forTypeIdentifier: type.identifier, fileOptions: [], visibility: .all
    ) { completion in
      let progress = Foundation.Progress(totalUnitCount: 1)
      let task = Task {
        do {
          let url = try await download()
          defer { TemporaryFiles.remove(url) }
          try Task.checkCancellation()
          completion(url, false, nil)
          progress.completedUnitCount = 1
          // The other app may still be reading the file after this returns. Canceling ends the wait,
          // and if the app is closed first, the file is removed at the next launch.
          try? await Task.sleep(for: .seconds(5 * 60))
        } catch {
          completion(nil, false, error)
        }
      }
      progress.cancellationHandler = { task.cancel() }
      return progress
    }
    provider.registerDataRepresentation(
      forTypeIdentifier: Self.dragIdentifier, visibility: .ownProcess
    ) { completion in
      completion(Data(), nil)
      return nil
    }
    return provider
  }
}
