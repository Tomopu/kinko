import Foundation

public struct WorkspaceItem: Codable, Equatable, Identifiable, Sendable {
  public var id: UUID
  public var name: String
  /// フォルダなら中身（空でも nil ではない）、ファイルなら nil
  public var children: [WorkspaceItem]?
  /// ファイルの本文。フォルダと表では空
  public var text: String
  /// 表のファイルなら中身。テキストのファイルとフォルダでは nil。
  /// 種類は作ったときに決まり、名前（拡張子）を変えても変わらない
  public var sheet: Workbook?
  /// PDF の中身（そのままのバイト列）。PDF でなければ nil。見るだけで、金庫の中では書き換えない
  public var data: Data?

  public var isFolder: Bool { children != nil }
  public var isSheet: Bool { sheet != nil }
  public var isPDF: Bool { data != nil }

  public static func file(_ name: String, text: String = "") -> WorkspaceItem {
    WorkspaceItem(id: UUID(), name: name, children: nil, text: text)
  }

  public static func sheet(_ name: String, workbook: Workbook = Workbook()) -> WorkspaceItem {
    WorkspaceItem(id: UUID(), name: name, children: nil, text: "", sheet: workbook)
  }

  public static func pdf(_ name: String, data: Data) -> WorkspaceItem {
    WorkspaceItem(id: UUID(), name: name, children: nil, text: "", data: data)
  }

  public static func folder(_ name: String, children: [WorkspaceItem] = []) -> WorkspaceItem {
    WorkspaceItem(id: UUID(), name: name, children: children.sortedForDisplay(), text: "")
  }

  /// 中身は同じで、自分と中の項目すべてに新しい id を付けたもの
  func duplicated() -> WorkspaceItem {
    var copy = self
    copy.id = UUID()
    copy.children = children?.map { $0.duplicated() }
    return copy
  }
}

public enum WorkspaceError: Error, Equatable, LocalizedError {
  case unsupportedVersion(Int)
  case invalidName
  case duplicateName(String)
  case notFound
  case notAFolder
  case cannotMoveIntoItself
  case invalidSheetName
  /// 中身の形が壊れている（復号はできたので改ざんではなく、書き出しの不具合など）
  case corrupted

  public var errorDescription: String? {
    switch self {
    case .unsupportedVersion(let v): "このアプリより新しい形式の金庫です（形式 \(v)）。アプリを更新してください。"
    case .invalidName: "その名前は使えません。空の名前や「/」を含む名前は付けられません。"
    case .duplicateName(let name): "「\(name)」はすでにあります。"
    case .notFound: "項目が見つかりません。"
    case .notAFolder: "フォルダではありません。"
    case .cannotMoveIntoItself: "フォルダを、そのフォルダ自身の中へは移動できません。"
    case .corrupted: "金庫の中身の形が壊れていて読めませんでした。"
    case .invalidSheetName: "そのシート名は使えません。31 文字以内で、[ ] : * ? / \\ は使えません。"
    }
  }
}
