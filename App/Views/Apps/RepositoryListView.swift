import SwiftUI

struct RepositoryListView: View {
  @Binding var section: AppsSection
  var device: Device
  var model: AppsModel
  var service: DeviceService

  @Environment(RepositoryStore.self) private var repositories
  @Environment(AppNavigator.self) private var navigator
  @State private var feeds: [RepositoryFeed] = []
  @State private var isLoading = false
  /// Changes after every load, so the loading row asks for the next page.
  @State private var loadCount = 0
  @State private var searchText = ""

  private var isPending: Bool { feeds.contains(where: \.isPending) }

  private func item(id: String) -> RepositoryItem? {
    feeds.lazy.flatMap(\.items).first { $0.id == id }
  }

  var body: some View {
    List(selection: navigator.showsAppDetailBeside ? navigator.selectedApp { item(id: $0) } : nil) {
      AppsSectionPicker(section: $section)
      ForEach(feeds) { feed in
        let items = visibleItems(of: feed)
        let showsError = feed.errorMessage != nil && searchText.isEmpty && !hasOnlyErrors
        if !items.isEmpty || showsError {
          Section(isExpanded: isExpanded(feed)) {
            ForEach(items) { item in
              AppRowLink(destination: .app(id: item.id, catalogItem: item)) {
                RepositoryRow(item: item, installed: model.installedApp(id: item.id))
              }
              .tag(item.id)
              // Otherwise a row can stay the link it was before the details moved beside it.
              .id("\(item.id) \(navigator.showsAppDetailBeside)")
            }
            if showsError, let errorMessage = feed.errorMessage {
              Text(errorMessage).foregroundStyle(.secondary).font(.footnote)
              Button("Try Again", systemImage: "arrow.clockwise") { retry(feed) }
            }
          } header: {
            if isCollapsible {
              header(for: feed)
            } else if feeds.count > 1 {
              Text(feed.source.title)
            }
          }
        }
      }
      if isPending {
        HStack {
          Spacer()
          ProgressView()
          Spacer()
        }
        .listRowSeparator(.hidden)
        .task(id: loadCount) { await loadNext() }
      }
    }
    .listSectionSpacing(.compact)
    .readableWidth(isColumn: navigator.showsAppDetailBeside)
    .overlay { stateOverlay }
    .searchable(text: $searchText, prompt: "Search Apps")
    .refreshable { reset() }
    .task(id: repositories.enabledSources) {
      if feeds.map(\.source) != repositories.enabledSources { reset() }
    }
  }

  /// Repositories can be hidden except while searching, so every result shows.
  private var isCollapsible: Bool { searchText.isEmpty }

  private func isExpanded(_ feed: RepositoryFeed) -> Binding<Bool> {
    Binding {
      !isCollapsible || !repositories.isCollapsed(feed.source)
    } set: { isExpanded in
      repositories.setCollapsed(!isExpanded, for: feed.source)
    }
  }

  private func header(for feed: RepositoryFeed) -> some View {
    let isExpanded = isExpanded(feed)
    return Button {
      withAnimation(.smooth) { isExpanded.wrappedValue.toggle() }
    } label: {
      HStack {
        Text(feed.source.title)
        Spacer()
        Image(systemName: "chevron.right")
          .font(.footnote.weight(.semibold))
          .rotationEffect(.degrees(isExpanded.wrappedValue ? 90 : 0))
      }
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityLabel(feed.source.title)
    .accessibilityValue(isExpanded.wrappedValue ? String(localized: "Shown") : String(localized: "Hidden"))
    .accessibilityHint(isExpanded.wrappedValue ? String(localized: "Hides this repository's apps") : String(localized: "Shows this repository's apps"))
  }

  /// Every repository failed before listing any app.
  private var hasOnlyErrors: Bool {
    !feeds.isEmpty && feeds.allSatisfy { $0.items.isEmpty && $0.errorMessage != nil }
  }

  @ViewBuilder
  private var stateOverlay: some View {
    if repositories.enabledSources.isEmpty {
      ContentUnavailableView {
        Label("No Repositories", systemImage: "server.rack")
      } description: {
        Text("Turn on a repository to browse its apps.")
      } actions: {
        AppsLink(destination: .repositories) { Text("Repositories") }
      }
    } else if hasOnlyErrors, let message = feeds.first?.errorMessage {
      ErrorStateView(message: message) { feeds.indices.forEach { feeds[$0].errorMessage = nil } }
    } else if !feeds.isEmpty, feeds.allSatisfy({ $0.items.isEmpty && !$0.isPending && $0.errorMessage == nil }) {
      ContentUnavailableView(
        "No Apps", systemImage: "square.grid.2x2",
        description: Text("The repositories you turned on don't have any apps."))
    }
  }

  private func visibleItems(of feed: RepositoryFeed) -> [RepositoryItem] {
    guard !searchText.isEmpty else { return feed.items }
    return feed.items.filter {
      $0.title.localizedCaseInsensitiveContains(searchText)
        || $0.id.localizedCaseInsensitiveContains(searchText)
    }
  }

  private func reset() {
    feeds = repositories.enabledSources.map(RepositoryFeed.init(source:))
  }

  private func retry(_ feed: RepositoryFeed) {
    guard let index = feeds.firstIndex(where: { $0.id == feed.id }) else { return }
    feeds[index].errorMessage = nil
  }

  /// Whether the feed a page was loaded for is still shown: the repositories may have changed, or
  /// the list may have been refreshed, while the page loaded.
  private func isCurrent(_ generation: UUID, at index: Int) -> Bool {
    index < feeds.count && feeds[index].generation == generation
  }

  /// Loads the repositories one page at a time, in order.
  private func loadNext() async {
    guard !isLoading, let index = feeds.firstIndex(where: \.isPending),
      let url = feeds[index].nextURL
    else { return }
    let source = feeds[index].source
    let generation = feeds[index].generation
    isLoading = true
    defer {
      isLoading = false
      loadCount += 1
    }
    do {
      let page = try await RepositoryClient().page(at: url)
      guard isCurrent(generation, at: index) else { return }
      feeds[index].items.append(contentsOf: page.packages)
      feeds[index].visited.insert(url)
      feeds[index].nextURL = page.nextURL(after: url, in: source).flatMap { next in
        // A repository whose pages link back to each other would otherwise load forever.
        let feed = feeds[index]
        let isNew = !feed.visited.contains(next)
        return isNew && feed.visited.count < RepositoryClient.maximumPages ? next : nil
      }
    } catch is CancellationError {
    } catch let error as URLError where error.code == .cancelled {
    } catch {
      guard isCurrent(generation, at: index) else { return }
      feeds[index].errorMessage = DeviceError.message(for: error)
    }
  }
}

/// A repository's apps, as far as they've loaded.
private struct RepositoryFeed: Identifiable {
  var source: RepositorySource
  var items: [RepositoryItem] = []
  var nextURL: URL?
  var visited: Set<URL> = []
  var errorMessage: String?
  /// Changes when the list is loaded again, so a page that was still loading is discarded.
  var generation = UUID()

  var id: URL { source.id }
  var isPending: Bool { nextURL != nil && errorMessage == nil }

  init(source: RepositorySource) {
    self.source = source
    nextURL = source.url
  }
}

private struct RepositoryRow: View {
  var item: RepositoryItem
  var installed: InstalledApp?

  var body: some View {
    HStack(spacing: 12) {
      RepositoryIcon(uri: item.iconUri, size: 44)
      VStack(alignment: .leading, spacing: 2) {
        Text(item.title).lineLimit(2)
        if let summary = item.shortDescription {
          Text(summary)
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(2)
        }
        if let installed {
          let hasUpdate = item.manifest?.hasUpdate(over: installed.version) == true
          Text(hasUpdate ? String(localized: "Update Available") : String(localized: "Repository.Installed", defaultValue: "Installed"))
            .font(.caption)
            .foregroundStyle(.tint)
        }
      }
    }
  }
}

/// A repository app's icon, downloaded from the repository.
struct RepositoryIcon: View {
  var uri: String?
  var size: CGFloat

  private var url: URL? { uri.flatMap(URL.init(string:)) }

  var body: some View {
    let url = url
    CachedIcon(key: url.map(IconCache.key(url:)), size: size) {
      guard let url else { throw URLError(.badURL) }
      let (data, response) = try await URLSession.shared.data(from: url)
      if let http = response as? HTTPURLResponse, http.statusCode != 200 {
        throw URLError(.badServerResponse)
      }
      return data
    }
  }
}
