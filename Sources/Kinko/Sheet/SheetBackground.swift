import Foundation

/// ダークモードのときの表の背景。既定は Excel と同じ白
enum SheetBackground: String, CaseIterable {
  case light
  case dark

  static let key = "sheetBackground"

  var title: String {
    switch self {
    case .light: "白（ライト）"
    case .dark: "黒（ダーク）"
    }
  }
}
