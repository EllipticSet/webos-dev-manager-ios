import QuickLook
import SwiftUI
import UniformTypeIdentifiers

struct FilesRootView: View {
  var device: Device

  @Environment(DeviceStore.self) private var store
  @Environment(AppNavigator.self) private var navigator
  @State private var home: LoadState<String> = .loading

  var body: some View {
    ScreenStack(tab: .files) {
      Group {
        switch home {
        case .loading:
          ProgressView("Connecting…")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
          ErrorStateView(message: message) { Task { await loadHome() } }
        case .loaded(let directory):
          DirectoryView(directory: directory, device: device, isRoot: true)
        }
      }
      .appMenu()
      .navigationDestination(for: Route.self) { route in
        if case .folder(let directory) = route {
          DirectoryView(directory: directory, device: device)
        }
      }
    }
    .task { if home.value == nil { await loadHome() } }
  }

  private func loadHome() async {
    home = .loading
    do {
      home = .loaded(try await store.service(for: device).session.homeDirectory())
    } catch is CancellationError {
    } catch {
      home = .failed(DeviceError.message(for: error))
    }
  }
}

struct DirectoryView: View {
  var directory: String
  var device: Device
  var isRoot = false

  @Environment(DeviceStore.self) private var store
  @Environment(OperationCenter.self) private var operations
  @Environment(AppNavigator.self) private var navigator
  @State private var files: LoadState<[RemoteFile]> = .loading
  @State private var selection = Set<String>()
  @State private var editMode = EditMode.inactive
  @State private var isUploading = false
  @State private var uploadsToConfirm: [URL] = []
  /// The file shown beside the list when there's room.
  @State private var shownFileID: RemoteFile.ID?
  @State private var showsDetailBeside = false
  @State private var width: CGFloat = 0
  @State private var fold: CGRect?
  @State private var isCreatingFolder = false
  @State private var newFolderName = ""
  @State private var isGoingToPath = false
  @State private var pathToOpen = ""
  @State private var filesToDelete: [RemoteFile] = []

  private var session: DeviceSession { store.service(for: device).session }
  private var selectedFiles: [RemoteFile] {
    files.value?.filter { selection.contains($0.id) } ?? []
  }

  var body: some View {
    content
      .navigationTitle(directory == "/" ? "/" : (directory as NSString).lastPathComponent)
      .navigationSubtitle(shortenedDirectory)
      .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
      .onVerticalFoldChange { fold = $0 }
      .navigationBarTitleDisplayMode(.inline)
      .environment(\.editMode, $editMode)
      .toolbar { toolbar }
      .toolbar(editMode.isEditing ? .hidden : .automatic, for: .tabBar)
      .task { await load() }
      .refreshable { await load() }
      // In the background so it doesn't compete with the other tabs' file panels.
      .background {
        Color.clear.fileImporter(
          isPresented: $isUploading, allowedContentTypes: [.item], allowsMultipleSelection: true
        ) { result in
          upload(result)
        }
      }
      .fileDrop("Upload to This Folder", systemImage: "arrow.up.doc") { confirmUpload($0) }
      .onScreenCommand(in: .files) { command in
        // The folders below this one in the stack hear it too.
        guard isRoot ? navigator.filesPath.isEmpty : navigator.filesPath.last == .folder(directory) else {
          return false
        }
        switch command {
        case .refresh: Task { await load() }
        case .uploadFiles: isUploading = true
        case .newFolder: startNewFolder()
        case .installIPK, .newTerminal: return false
        }
        return true
      }
      .onDetailFitChange { showsDetailBeside = $0 }
      .confirmationAlert(
        replaceTitle, presenting: confirmation(of: $uploadsToConfirm),
        message: { _ in "Files with the same name in this folder will be overwritten." },
        actionTitle: "Replace", role: .destructive
      ) {
        startUpload($0)
      } onCancel: {
        removeDroppedCopies($0)
      }
      .alert("New Folder", isPresented: $isCreatingFolder) {
        TextField("Name", text: $newFolderName)
        Button("Create") { createFolder() }
        Button("Cancel", role: .cancel) {}
      }
      .alert("Go to Folder", isPresented: $isGoingToPath) {
        TextField("Path", text: $pathToOpen)
          .textInputAutocapitalization(.never)
          .autocorrectionDisabled()
        Button("Go") { goToPath() }
        Button("Cancel", role: .cancel) {}
      } message: {
        Text("Enter an absolute path, such as /media/developer.")
      }
      .confirmationAlert(
        deleteTitle, presenting: confirmation(of: $filesToDelete),
        message: { _ in "This action can't be undone." }, actionTitle: "Delete", role: .destructive
      ) { delete($0) }
  }

  /// The path, without its beginning when it's too long for the bar: its end says more, and the
  /// system would cut that off instead, or let the path cross iPhone Duo's fold.
  private var shortenedDirectory: String {
    // The space beside the bar's buttons, at the width of the subtitle's average character.
    let limit = max(20, Int(((fold?.minX ?? width) - 100) / 6.6))
    return directory.count > limit ? "…" + directory.suffix(limit - 1) : directory
  }

  @ViewBuilder
  private var content: some View {
    switch files {
    case .loading:
      ProgressView("Loading…")
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    case .failed(let message):
      ErrorStateView(message: message) { Task { await load() } }
    case .loaded(let items):
      ListDetailColumns(showsDetail: showsDetailBeside, listWidth: 420) {
        list(of: items)
      } detail: {
        details(of: items.first { $0.id == shownFileID })
      }
    }
  }

  @ViewBuilder
  private func details(of file: RemoteFile?) -> some View {
    if let file {
      FileDetailView(file: file) {
        open(file)
      } download: {
        download([file])
      } delete: {
        filesToDelete = [file]
      }
    } else {
      ContentUnavailableView(
        "No File Selected", systemImage: "doc",
        description: Text("Choose a file to see its details."))
    }
  }

  private func list(of items: [RemoteFile]) -> some View {
    // A list with a selection binding treats a tap as selecting, which would stop rows from opening.
    List(items, selection: editMode.isEditing ? $selection : nil) { file in
      row(for: file)
    }
    // Set explicitly, as an empty list is white otherwise.
    .scrollContentBackground(.hidden)
    .background(Color(.systemGroupedBackground))
    .overlay {
      if items.isEmpty {
        ContentUnavailableView("Empty Folder", systemImage: "folder")
      }
    }
    .readableWidth(isColumn: showsDetailBeside)
  }

  @ToolbarContentBuilder
  private var toolbar: some ToolbarContent {
    if editMode.isEditing {
      ToolbarItem(placement: .confirmationAction) {
        Button("Done", systemImage: "checkmark", role: .confirm) { setEditing(false) }
      }
    } else {
      // Separate items rather than one menu, so the system moves the ones that don't fit into its
      // own overflow menu, which on iPhone Duo is the only one the vertical bar should have.
      ToolbarItemGroup(placement: .primaryAction) {
        Button("Upload Files…", systemImage: "arrow.up.doc") { isUploading = true }
        Button("New Folder…", systemImage: "folder.badge.plus") { startNewFolder() }
      }
      ToolbarItemGroup(placement: .primaryAction) {
        Button("Select", systemImage: "checklist") { setEditing(true) }
        Menu("Go To", systemImage: "arrow.turn.left.up") {
          if directory != "/" {
            Button("Parent Folder", systemImage: "arrow.up") {
              navigate(to: (directory as NSString).deletingLastPathComponent)
            }
          }
          Button("Go to Folder…", systemImage: "arrow.right") {
            pathToOpen = directory
            isGoingToPath = true
          }
        }
      }
    }
    if editMode.isEditing {
      ToolbarItemGroup(placement: .bottomBar) {
        Button("Download", systemImage: "square.and.arrow.down") { download(selectedFiles) }
          .disabled(selectedFiles.isEmpty || selectedFiles.contains { $0.isDirectory })
        Spacer()
        Button("Delete", systemImage: "trash", role: .destructive) { filesToDelete = selectedFiles }
          .disabled(selectedFiles.isEmpty)
      }
    }
  }

  private func startNewFolder() {
    newFolderName = ""
    isCreatingFolder = true
  }

  private func navigate(to directory: String) {
    navigator.filesPath.append(.folder(directory))
  }

  private func setEditing(_ isEditing: Bool) {
    withAnimation(.smooth) {
      editMode = isEditing ? .active : .inactive
      selection = []
    }
  }

  private func goToPath() {
    let target = pathToOpen.trimmingCharacters(in: .whitespacesAndNewlines)
    guard target.hasPrefix("/"), target != directory else { return }
    navigate(to: target)
  }

  private func row(for file: RemoteFile) -> some View {
    Group {
      if file.isDirectory {
        NavigationLink(value: Route.folder(file.path)) { FileRow(file: file) }
      } else {
        Button {
          if showsDetailBeside { shownFileID = file.id } else { open(file) }
        } label: {
          FileRow(file: file)
        }
        .foregroundStyle(.primary)
        .listRowBackground(isShown(file) ? Color(.tertiarySystemFill) : nil)
        .accessibilityAddTraits(isShown(file) ? .isSelected : [])
        .onDrag {
          let session = session
          return file.itemProvider { try await Self.fetch(file, session: session, progress: nil) }
        }
      }
    }
    .swipeActions {
      Button("Delete", systemImage: "trash") { filesToDelete = [file] }
        .tint(.red)
      if !file.isDirectory {
        Button("Download", systemImage: "square.and.arrow.down") { download([file]) }
      }
    }
    .contextMenu {
      if !file.isDirectory {
        Button("Open", systemImage: "eye") { open(file) }
        Button("Download", systemImage: "square.and.arrow.down") { download([file]) }
      }
      Button("Delete", systemImage: "trash", role: .destructive) { filesToDelete = [file] }
    }
  }

  private func isShown(_ file: RemoteFile) -> Bool {
    showsDetailBeside && !editMode.isEditing && file.id == shownFileID
  }

  private func deleteTitle(_ files: [RemoteFile]) -> LocalizedStringResource {
    files.count == 1 ? "Delete “\(files[0].name)”?" : "Delete \(files.count) Items?"
  }

  /// Presents a confirmation while `items` isn't empty.
  private func confirmation<Item>(of items: Binding<[Item]>) -> Binding<[Item]?> {
    Binding { items.wrappedValue.isEmpty ? nil : items.wrappedValue } set: {
      items.wrappedValue = $0 ?? []
    }
  }

  private func load() async {
    do {
      files = .loaded(try await session.list(directory))
    } catch is CancellationError {
    } catch {
      files = .failed(DeviceError.message(for: error))
    }
  }

  private nonisolated static func fetch(
    _ file: RemoteFile, session: DeviceSession, progress: OperationCenter.Progress?
  ) async throws -> URL {
    let destination = try TemporaryFiles.makeURL(named: file.name)
    let total = file.size
    do {
      try await session.download(file.path, to: destination) { written in
        progress?(total > 0 ? Double(written) / Double(total) : nil, file.name)
      }
    } catch {
      TemporaryFiles.remove(destination)
      throw error
    }
    return destination
  }

  private func open(_ file: RemoteFile) {
    let session = session
    let navigator = navigator
    operations.run("Opening \(file.name)", itemID: file.path) { progress in
      navigator.present(.preview(try await Self.fetch(file, session: session, progress: progress)))
    }
  }

  private func download(_ items: [RemoteFile]) {
    guard !items.isEmpty else { return }
    let session = session
    let navigator = navigator
    operations.run("Downloading from TV", continuesInBackground: true, allowsRepeats: true) { progress in
      var urls: [URL] = []
      do {
        for file in items {
          urls.append(try await Self.fetch(file, session: session, progress: progress))
        }
      } catch {
        urls.forEach(TemporaryFiles.remove)
        throw error
      }
      navigator.present(.export(urls))
    }
  }

  private func upload(_ result: Result<[URL], Error>) {
    guard case .success(let urls) = result, !urls.isEmpty else { return }
    confirmUpload(urls)
  }

  private func confirmUpload(_ urls: [URL]) {
    let existing = Set(files.value?.map(\.name) ?? [])
    if urls.contains(where: { existing.contains($0.lastPathComponent) }) {
      uploadsToConfirm = urls
    } else {
      startUpload(urls)
    }
  }

  private func replaceTitle(_ urls: [URL]) -> LocalizedStringResource {
    urls.count == 1 ? "Replace “\(urls[0].lastPathComponent)”?" : "Replace Existing Files?"
  }

  private func startUpload(_ urls: [URL]) {
    let directory = directory
    let session = session
    // Access starts here rather than in the operation, which may have to wait for others.
    let accessed = urls.filter { $0.startAccessingSecurityScopedResource() }
    operations.run("Uploading to TV", continuesInBackground: true, allowsRepeats: true) { progress in
      defer {
        accessed.forEach { $0.stopAccessingSecurityScopedResource() }
        removeDroppedCopies(urls)
      }
      for url in urls {
        let name = url.lastPathComponent
        try await session.uploadReplacing(url, to: directory.appendingPathSegment(name)) {
          progress($0, name)
        }
      }
      await load()
    }
  }

  /// Only files dropped here are copies. Those from the file panel are the originals.
  private func removeDroppedCopies(_ urls: [URL]) {
    urls.filter(TemporaryFiles.contains).forEach(TemporaryFiles.remove)
  }

  private func createFolder() {
    let name = newFolderName.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty, !name.contains("/") else { return }
    let path = directory.appendingPathSegment(name)
    let session = session
    operations.run("Creating Folder", allowsRepeats: true) { _ in
      try await session.makeDirectory(path)
      await load()
    }
  }

  private func delete(_ items: [RemoteFile]) {
    let session = session
    operations.run("Deleting", allowsRepeats: true) { progress in
      for file in items {
        progress(nil, file.name)
        try await session.remove(file.path, recursive: file.isDirectory && !file.isLink)
      }
      selection = []
      editMode = .inactive
      await load()
    }
  }
}

/// A file's details, beside the list of its folder.
private struct FileDetailView: View {
  var file: RemoteFile
  var open: () -> Void
  var download: () -> Void
  var delete: () -> Void

  var body: some View {
    Form {
      Section {
        VStack(spacing: 12) {
          Image(systemName: file.systemImage)
            .font(.system(size: 56))
            .foregroundStyle(.tint)
            .accessibilityHidden(true)
          Text(file.name)
            .font(.title3.bold())
            .multilineTextAlignment(.center)
            .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity)
        .listRowBackground(Color.clear)
      }
      Section {
        DetailRow(title: "Size", value: file.size.formatted(.byteCount(style: .file)))
        if let modified = file.modified {
          DetailRow(title: "Modified", value: modified.formatted(date: .abbreviated, time: .shortened))
        }
        if !file.mode.isEmpty { DetailRow(title: "Permissions", value: file.mode) }
        if let owner = file.owner { DetailRow(title: "Owner", value: owner) }
        if let target = file.linkTarget { DetailRow(title: "Link To", value: target) }
        DetailRow(title: "Path", value: file.path)
      }
      Section {
        Button("Open", systemImage: "eye", action: open)
        Button("Download", systemImage: "square.and.arrow.down", action: download)
        DestructiveRow(title: "Delete", action: delete)
      }
    }
    .readableWidth()
  }
}

private struct FileRow: View {
  var file: RemoteFile

  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: file.systemImage)
        .foregroundStyle(file.isDirectory ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
        .frame(width: 28)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 2) {
        Text(file.name).lineLimit(2)
        Text(subtitle)
          .font(.caption)
          .foregroundStyle(.secondary)
          .lineLimit(1)
      }
    }
    .contentShape(.rect)
  }

  private var subtitle: String {
    var parts: [String] = []
    if !file.isDirectory {
      parts.append(file.size.formatted(.byteCount(style: .file)))
    }
    if let modified = file.modified {
      parts.append(modified.formatted(date: .abbreviated, time: .shortened))
    }
    if !file.mode.isEmpty { parts.append(file.mode) }
    return parts.joined(separator: " · ")
  }
}
