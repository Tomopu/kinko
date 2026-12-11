import KinkoCore
import SwiftUI

/// 金庫そのものを表す一番上の行。ここへ落とすと一番上の階層へ移す
struct RootRow: View {
  @Environment(VaultSession.self) private var session
  let title: String

  @State private var isTargeted = false

  var body: some View {
    Label(title, systemImage: "lock.shield")
      .fontWeight(.semibold)
      .lineLimit(1)
      .frame(maxWidth: .infinity, alignment: .leading)
      .contentShape(Rectangle())
      .dropDestination(for: ItemReference.self) { references, _ in
        guard let reference = references.first else { return false }
        return session.move(reference.id, to: nil)
      } isTargeted: { isTargeted = $0 }
      .background {
        if isTargeted {
          RoundedRectangle(cornerRadius: 6)
            .fill(Color.accentColor.opacity(0.25))
            .padding(-4)
        }
      }
  }
}

/// フォルダとファイルの木。フォルダは名前をクリックしても開け閉めできる
struct SidebarTree: View {
  let items: [WorkspaceItem]
  @Binding var expanded: Set<WorkspaceItem.ID>

  var body: some View {
    ForEach(items) { item in
      if let children = item.children {
        DisclosureGroup(isExpanded: isExpanded(item.id)) {
          SidebarTree(items: children, expanded: $expanded)
        } label: {
          SidebarRow(item: item) { expanded.formSymmetricDifference([item.id]) }
        }
      } else {
        SidebarRow(item: item)
      }
    }
  }

  private func isExpanded(_ id: WorkspaceItem.ID) -> Binding<Bool> {
    Binding(get: { expanded.contains(id) }, set: { if $0 { expanded.insert(id) } else { expanded.remove(id) } })
  }
}

/// サイドバーの 1 行。ドラッグでき、フォルダの上に落とせばその中へ、ファイルの上に落とせばそのファイルと同じフォルダへ移す
private struct SidebarRow: View {
  @Environment(VaultSession.self) private var session
  let item: WorkspaceItem
  /// フォルダの名前をクリックしたときに開け閉めする
  var toggle: (() -> Void)?

  @State private var isTargeted = false

  var body: some View {
    Label(item.name, systemImage: item.symbolName)
      .lineLimit(1)
      .frame(maxWidth: .infinity, alignment: .leading)
      .contentShape(Rectangle())
      // クリックを受け取るとリストが行を選ばなくなるので、選ぶのもここでする
      .simultaneousGesture(
        TapGesture().onEnded {
          session.selection = item.id
          toggle?()
        }, isEnabled: toggle != nil)
      .draggable(ItemReference(id: item.id)) {
        Label(item.name, systemImage: item.symbolName)
          .padding(6)
      }
      .dropDestination(for: ItemReference.self) { references, _ in
        guard let reference = references.first else { return false }
        return session.move(reference.id, to: session.workspace.folderForNewItem(selection: item.id))
      } isTargeted: { targeted in
        isTargeted = targeted && item.isFolder
      }
      .background {
        if isTargeted {
          RoundedRectangle(cornerRadius: 6)
            .fill(Color.accentColor.opacity(0.25))
            .padding(-4)
        }
      }
  }
}

extension WorkspaceItem {
  var isMarkdown: Bool {
    ["md", "markdown"].contains((name as NSString).pathExtension.lowercased())
  }

  /// 中に線のない、形だけのアイコンにする（一覧が細かい模様だらけにならないように）
  var symbolName: String {
    if isFolder { return "folder" }
    if isPDF { return "book.closed" }
    return isSheet ? "tablecells" : "doc"
  }
}
