import AppKit
import KinkoCore
import UniformTypeIdentifiers

/// 金庫やファイルを選ぶパネル。選ばれなければ nil
@MainActor
enum FilePanels {
  static let vaultType = UTType(filenameExtension: "kinko", conformingTo: .data) ?? .data
  private static let exportWarning = "書き出したファイルは暗号化されません。ほかのアプリやバックアップ、Spotlight からも読めるようになります。"

  static func newVault() -> URL? {
    let panel = NSSavePanel()
    panel.allowedContentTypes = [vaultType]
    panel.nameFieldStringValue = "金庫.kinko"
    return panel.runModal() == .OK ? panel.url : nil
  }

  static func existingVault() -> URL? {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [vaultType]
    panel.allowsMultipleSelection = false
    return panel.runModal() == .OK ? panel.url : nil
  }

  /// 金庫へ読み込むファイルやフォルダ
  static func imports() -> [URL] {
    let panel = NSOpenPanel()
    panel.canChooseFiles = true
    panel.canChooseDirectories = true
    panel.allowsMultipleSelection = true
    panel.prompt = "読み込む"
    panel.message = "テキスト・Markdown・CSV・Excel（.xlsx）・PDF を読み込めます。元のファイルは暗号化されないまま残るので、不要なら自分で削除してください。"
    return panel.runModal() == .OK ? panel.urls : []
  }

  /// フォルダを書き出す場所。同じ名前があれば「 2」「 3」と番号を付けた場所を返す
  static func exportFolder(named name: String) -> URL? {
    let panel = NSOpenPanel()
    panel.canChooseFiles = false
    panel.canChooseDirectories = true
    panel.canCreateDirectories = true
    panel.prompt = "ここに書き出す"
    panel.message = "「\(name)」を選んだ場所にフォルダごと書き出します。" + exportWarning
    guard panel.runModal() == .OK, let directory = panel.url else { return nil }
    var target = directory.appendingPathComponent(name)
    var number = 2
    while FileManager.default.fileExists(atPath: target.path) {
      target = directory.appendingPathComponent("\(name) \(number)")
      number += 1
    }
    return target
  }

  /// ファイルを書き出す場所。上書きの確認は保存パネルがする
  static func exportFile(_ item: WorkspaceItem) -> URL? {
    let panel = NSSavePanel()
    panel.nameFieldStringValue = FileTransfer.exportName(for: item)
    panel.canCreateDirectories = true
    panel.message = item.isSheet ? exportWarning + "名前を .csv にすると、最初のシートだけを CSV で書き出します。" : exportWarning
    if item.isSheet {
      panel.allowedContentTypes = [UTType(filenameExtension: "xlsx") ?? .data, .commaSeparatedText, .tabSeparatedText]
    }
    return panel.runModal() == .OK ? panel.url : nil
  }
}
