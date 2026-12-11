import Foundation

/// 金庫の中身（フォルダとファイルの木）。まるごと 1 つの平文にして（Workspace+Storage.swift）、1 つの暗号文にする。
/// ファイル名・ファイル数・各ファイルの大きさも暗号文の中に隠れる
/// （ファイルごとに暗号化してディスクに並べる方式だと、これらは外から見えてしまう）
public struct Workspace: Codable, Equatable, Sendable {
  /// 中身の形式のバージョン。2 で表（WorkspaceItem.sheet）が、3 でセルの書式（Sheet.styles）が、4 で折り返し・縦の配置・行の高さが、
  /// 5 で罫線の種類と色が、6 で PDF（WorkspaceItem.data）とフォントの種類・大きさが加わった
  /// （形式 5 までのアプリは PDF を空のテキストとして読み、保存すると中身を落とす）、7 で文字の切り詰め（CellStyle.clips）が加わった。
  /// 8 で PDF などのバイト列を、木の JSON の外に並べる形になった（開く・保存するのが速くなる）
  public static let currentVersion = 8

  /// 中身が Kinko のワークスペースであることと、その形式のバージョン
  public var kinkoWorkspace = Workspace.currentVersion
  public var items: [WorkspaceItem]

  public init(items: [WorkspaceItem] = []) {
    self.items = items.sortedForDisplay()
  }

  // MARK: - 探す

  public func item(_ id: UUID) -> WorkspaceItem? {
    items.first(id)
  }

  /// 新しい項目を置くフォルダ。フォルダを選んでいればその中、ファイルならその隣、何も選んでいなければ一番上（nil）
  public func folderForNewItem(selection: UUID?) -> UUID? {
    guard let selection, let selected = item(selection) else { return nil }
    return selected.isFolder ? selection : items.parent(of: selection) ?? nil
  }

  /// 項目を含むフォルダの id。外側から順に並べる。一番上にある項目や見つからない項目なら空
  public func ancestors(of id: UUID) -> [UUID] {
    var result: [UUID] = []
    var current = id
    while let parent = items.parent(of: current) ?? nil {
      result.insert(parent, at: 0)
      current = parent
    }
    return result
  }

  /// 同じフォルダの中でかぶらない名前。「新規ファイル.txt」「新規ファイル 2.txt」…
  /// フォルダの名前は拡張子で分けない（「v1.2」が「v1 2.2」にならないように）
  public func uniqueName(_ name: String, in folder: UUID?, isFolder: Bool = false) -> String {
    let siblings = (try? children(of: folder)) ?? []
    let ext = isFolder ? "" : (name as NSString).pathExtension
    let stem = isFolder ? name : (name as NSString).deletingPathExtension
    var candidate = name
    var number = 2
    while siblings.contains(where: { $0.name.localizedCaseInsensitiveCompare(candidate) == .orderedSame }) {
      candidate = ext.isEmpty ? "\(stem) \(number)" : "\(stem) \(number).\(ext)"
      number += 1
    }
    return candidate
  }

  // MARK: - 変更

  public mutating func add(_ item: WorkspaceItem, to folder: UUID?) throws {
    var item = item
    item.name = try validatedName(item.name, in: folder, excluding: nil)
    if let folder {
      try modifyFolder(folder) { $0.append(item) }
    } else {
      items.append(item)
      items = items.sortedForDisplay()
    }
  }

  public mutating func rename(_ id: UUID, to name: String) throws {
    guard items.first(id) != nil else { throw WorkspaceError.notFound }
    let parent = items.parent(of: id) ?? nil
    let name = try validatedName(name, in: parent, excluding: id)
    if let parent {
      try modifyFolder(parent) { children in
        if let index = children.firstIndex(where: { $0.id == id }) { children[index].name = name }
      }
    } else if let index = items.firstIndex(where: { $0.id == id }) {
      items[index].name = name
      items = items.sortedForDisplay()
    }
  }

  /// 項目を別のフォルダ（nil なら一番上）へ移す。フォルダなら中身ごと移る。
  /// 移せないとき（自分の中へ入れる、同じ名前がある）は何も変えずにエラーにする
  public mutating func move(_ id: UUID, to folder: UUID?) throws {
    guard let item = item(id) else { throw WorkspaceError.notFound }
    if items.parent(of: id) == .some(folder) { return }
    if let folder, folder == id || item.children?.first(folder) != nil {
      throw WorkspaceError.cannotMoveIntoItself
    }
    // 取り除く前に確かめておく（途中で失敗して項目が消えるのを防ぐ）
    _ = try validatedName(item.name, in: folder, excluding: nil)
    remove(id)
    try add(item, to: folder)
  }

  /// 項目の写しを別のフォルダ（nil なら一番上）に作り、写しの id を返す。フォルダなら中身ごと写す。
  /// 同じ名前があれば Finder と同じく「〜 のコピー」にする。写しは元と別の項目なので、片方を直してももう片方は変わらない
  @discardableResult
  public mutating func copy(_ id: UUID, to folder: UUID?) throws -> UUID {
    guard let item = item(id) else { throw WorkspaceError.notFound }
    var copy = item.duplicated()
    copy.name = copyName(of: item, in: folder)
    try add(copy, to: folder)
    return copy.id
  }

  private func copyName(of item: WorkspaceItem, in folder: UUID?) -> String {
    let siblings = (try? children(of: folder)) ?? []
    guard siblings.contains(where: { $0.name.localizedCaseInsensitiveCompare(item.name) == .orderedSame }) else { return item.name }
    let ext = item.isFolder ? "" : (item.name as NSString).pathExtension
    let stem = item.isFolder ? item.name : (item.name as NSString).deletingPathExtension
    return uniqueName(ext.isEmpty ? "\(stem) のコピー" : "\(stem) のコピー.\(ext)", in: folder, isFolder: item.isFolder)
  }

  /// 項目を取り除く。フォルダなら中身ごと消える
  @discardableResult
  public mutating func remove(_ id: UUID) -> WorkspaceItem? {
    items.remove(id)
  }

  public mutating func setText(_ text: String, for id: UUID) {
    items.modify(id) { item in
      if !item.isFolder && !item.isSheet && !item.isPDF { item.text = text }
    }
  }

  public mutating func setSheet(_ workbook: Workbook, for id: UUID) {
    items.modify(id) { item in
      if item.isSheet { item.sheet = workbook }
    }
  }

  // MARK: - 内部

  private func children(of folder: UUID?) throws -> [WorkspaceItem] {
    guard let folder else { return items }
    guard let item = item(folder) else { throw WorkspaceError.notFound }
    guard let children = item.children else { throw WorkspaceError.notAFolder }
    return children
  }

  private func validatedName(_ name: String, in folder: UUID?, excluding id: UUID?) throws -> String {
    let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty, name != ".", name != "..", !name.contains("/") else {
      throw WorkspaceError.invalidName
    }
    let siblings = try children(of: folder)
    if siblings.contains(where: { $0.id != id && $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }) {
      throw WorkspaceError.duplicateName(name)
    }
    return name
  }

  private mutating func modifyFolder(_ folder: UUID, _ body: (inout [WorkspaceItem]) -> Void) throws {
    var result: Result<Void, WorkspaceError> = .failure(.notFound)
    items.modify(folder) { item in
      guard var children = item.children else {
        result = .failure(.notAFolder)
        return
      }
      body(&children)
      item.children = children.sortedForDisplay()
      result = .success(())
    }
    try result.get()
  }
}

extension [WorkspaceItem] {
  /// フォルダを先に、その中は Finder と同じ並び（数字は数として比べる）
  func sortedForDisplay() -> [WorkspaceItem] {
    sorted { a, b in
      if a.isFolder != b.isFolder { return a.isFolder }
      return a.name.localizedStandardCompare(b.name) == .orderedAscending
    }
  }

  fileprivate func first(_ id: UUID) -> WorkspaceItem? {
    for item in self {
      if item.id == id { return item }
      if let found = item.children?.first(id) { return found }
    }
    return nil
  }

  /// 親フォルダの id。一番上にあれば .some(nil)、見つからなければ nil
  fileprivate func parent(of id: UUID, under folder: UUID? = nil) -> UUID?? {
    for item in self {
      if item.id == id { return .some(folder) }
      if let found = item.children?.parent(of: id, under: item.id) { return found }
    }
    return nil
  }

  fileprivate mutating func modify(_ id: UUID, _ body: (inout WorkspaceItem) -> Void) {
    for index in indices {
      if self[index].id == id {
        body(&self[index])
        return
      }
      if self[index].children != nil {
        self[index].children!.modify(id, body)
      }
    }
  }

  fileprivate mutating func remove(_ id: UUID) -> WorkspaceItem? {
    if let index = firstIndex(where: { $0.id == id }) { return remove(at: index) }
    for index in indices where self[index].children != nil {
      if let removed = self[index].children!.remove(id) { return removed }
    }
    return nil
  }
}
