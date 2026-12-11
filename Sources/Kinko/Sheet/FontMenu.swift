import KinkoCore
import SwiftUI

/// フォントの種類を選ぶメニュー。よく使うものを並べ、それ以外は「ほかのフォント…」の一覧から選ぶ
struct FontFamilyMenu: View {
  let current: String?
  let apply: (String?) -> Void
  @State private var isChoosingOther = false

  /// よく使うフォント。この Mac にあるものだけを出す
  private static let common: [String] = {
    let installed = Set(NSFontManager.shared.availableFontFamilies)
    return [
      "Hiragino Sans", "Hiragino Mincho ProN", "Hiragino Maru Gothic ProN", "YuGothic", "YuMincho", "Osaka", "Klee",
      "Helvetica Neue", "Arial", "Times New Roman", "Georgia", "Courier New", "Menlo",
    ].filter(installed.contains)
  }()

  /// 「ヒラギノ角ゴシック」のような、この Mac の言語での名前
  static func displayName(_ family: String) -> String {
    NSFontManager.shared.localizedName(forFamily: family, face: nil)
  }

  var body: some View {
    Menu {
      Picker("フォント", selection: Binding(get: { current ?? "" }, set: { apply($0.isEmpty ? nil : $0) })) {
        Text("標準のフォント").tag("")
        Divider()
        ForEach(Self.common, id: \.self) { family in
          Text(Self.displayName(family)).tag(family)
        }
        // 一覧にないフォント（読み込んだ .xlsx のものなど）も、選んでいることが分かるように出す
        if let current, !Self.common.contains(current) {
          Divider()
          Text(Self.displayName(current)).tag(current)
        }
      }
      .pickerStyle(.inline)
      .labelsHidden()
      Divider()
      Button("ほかのフォント…") { isChoosingOther = true }
    } label: {
      Text(current.map(Self.displayName) ?? "標準のフォント").lineLimit(1)
    }
    .menuStyle(.borderlessButton)
    .frame(width: 132)
    .hoverLabel("フォント")
    .popover(isPresented: $isChoosingOther) {
      AllFontsList(current: current) { family in
        apply(family)
        isChoosingOther = false
      }
    }
  }
}

/// この Mac にあるすべてのフォントから選ぶ。名前で絞り込める
private struct AllFontsList: View {
  let current: String?
  let apply: (String) -> Void
  @State private var query = ""

  private var families: [String] {
    let all = NSFontManager.shared.availableFontFamilies.filter { !$0.hasPrefix(".") }
    guard !query.isEmpty else { return all }
    return all.filter { $0.localizedCaseInsensitiveContains(query) || FontFamilyMenu.displayName($0).localizedCaseInsensitiveContains(query) }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      TextField("フォントを探す", text: $query).textFieldStyle(.roundedBorder)
      List(families, id: \.self) { family in
        Button {
          apply(family)
        } label: {
          HStack {
            // 名前はそのフォントで見せる
            Text(FontFamilyMenu.displayName(family)).font(.custom(family, size: 13))
            Spacer()
            if family == current { Image(systemName: "checkmark") }
          }
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
      }
      .listStyle(.plain)
    }
    .padding(12)
    .frame(width: 260, height: 340)
  }
}
