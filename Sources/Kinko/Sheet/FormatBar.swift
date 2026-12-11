import KinkoCore
import SwiftUI

/// 書式バー。入力先のセルの書式を表示し、押すと選んだ範囲に反映する。
/// ボタンは機能ごとのまとまりで並べ、ウィンドウが狭いときはまとまりごと次の行へ折り返す（隠れるボタンを作らない）
struct FormatBar: View {
  @Bindable var model: SheetEditorModel
  @State private var isEditingBorders = false

  static let textPalette = [
    "C00000", "FF0000", "FFC000", "00B050", "0070C0", "7030A0",
    "833C0B", "806000", "375623", "1F4E78", "808080", "FFFFFF",
  ]
  private static let fillPalette = [
    "FCE4D6", "FFF2CC", "E2EFDA", "DDEBF7", "E4DFEC", "F2F2F2",
    "FF7C80", "FFFF00", "92D050", "00B0F0", "B4A7D6", "BFBFBF",
  ]

  var body: some View {
    let style = model.activeStyle
    // Google スプレッドシートと同じく、まとまりの間に縦線を入れる。折り返した行の端には縦線を出さない
    FlowLayout(spacing: 6, lineSpacing: 4) {
      HStack(spacing: 2) {
        FormatToggle(title: "元に戻す（⌘Z）", symbol: "arrow.uturn.backward", isOn: false) { model.undo() }
          .disabled(!model.canUndo)
        FormatToggle(title: "やり直す（⇧⌘Z）", symbol: "arrow.uturn.forward", isOn: false) { model.redo() }
          .disabled(!model.canRedo)
      }
      ToolbarSeparator()
      HStack(spacing: 2) {
        FontFamilyMenu(current: style.fontName) { model.setFontName($0) }
        Menu {
          Picker("文字の大きさ", selection: Binding(get: { style.fontSize ?? CellStyle.defaultFontSize }, set: { model.setFontSize($0) })) {
            ForEach(SheetEditorModel.fontSizes, id: \.self) { size in
              Text(Self.sizeText(size)).tag(size)
            }
          }
          .pickerStyle(.inline)
          .labelsHidden()
        } label: {
          Text(Self.sizeText(style.fontSize ?? CellStyle.defaultFontSize)).monospacedDigit()
        }
        .menuStyle(.borderlessButton)
        .frame(width: 48)
        .hoverLabel("文字の大きさ（ポイント）")
        FormatToggle(title: "文字を大きく", symbol: "textformat.size.larger", isOn: false) { model.stepFontSize(up: true) }
        FormatToggle(title: "文字を小さく", symbol: "textformat.size.smaller", isOn: false) { model.stepFontSize(up: false) }
      }
      ToolbarSeparator()
      HStack(spacing: 2) {
        FormatToggle(title: "太字（⌘B）", symbol: "bold", isOn: style.bold) { model.toggle(\.bold) }
          .keyboardShortcut("b")
        FormatToggle(title: "斜体（⌘I）", symbol: "italic", isOn: style.italic) { model.toggle(\.italic) }
          .keyboardShortcut("i")
        FormatToggle(title: "下線（⌘U）", symbol: "underline", isOn: style.underline) { model.toggle(\.underline) }
          .keyboardShortcut("u")
        FormatToggle(title: "取り消し線", symbol: "strikethrough", isOn: style.strikethrough) { model.toggle(\.strikethrough) }
        ColorButton(title: "文字の色", current: style.textColor, palette: Self.textPalette, noneLabel: "自動") { color in
          model.applyStyle { $0.textColor = color }
        } label: {
          Text("A").font(.system(size: 13, weight: .semibold))
        }
      }
      ToolbarSeparator()
      HStack(spacing: 2) {
        ColorButton(title: "塗りつぶしの色", current: style.fillColor, palette: Self.fillPalette, noneLabel: "塗りつぶしなし") { color in
          model.applyStyle { $0.fillColor = color }
        } label: {
          Image(systemName: "paintbrush.fill").font(.system(size: 11))
        }
        Button {
          isEditingBorders = true
        } label: {
          Image(systemName: "squareshape.split.2x2").frame(width: 26, height: 22).contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .hoverLabel("枠線（場所・線の種類・色）")
        .accessibilityLabel("枠線")
        .popover(isPresented: $isEditingBorders) { BorderPanel(model: model) }
      }
      ToolbarSeparator()
      HStack(spacing: 2) {
        OptionMenu(
          title: "水平方向の配置", options: [KinkoCore.HorizontalAlignment.left, .center, .right], selected: style.alignment,
          name: { ["left": "左揃え", "center": "中央揃え", "right": "右揃え"][$0.rawValue]! }
        ) { alignment in
          Image(systemName: "text.align\(alignment?.rawValue ?? "left")")
        } apply: { model.setAlignment($0) }
        OptionMenu(
          title: "垂直方向の配置", options: [KinkoCore.VerticalAlignment.top, .center, .bottom], selected: style.verticalAlignment ?? .bottom,
          name: { ["top": "上揃え", "center": "上下中央揃え", "bottom": "下揃え"][$0.rawValue]! }
        ) { alignment in
          Image(systemName: Self.verticalSymbol(alignment ?? .bottom))
        } apply: { model.setVerticalAlignment($0) }
        OptionMenu(
          title: "テキストの折り返し", options: SheetEditorModel.TextOverflow.allCases, selected: model.activeOverflow, name: \.title
        ) { overflow in
          OverflowIcon(overflow: overflow ?? .overflow)
        } apply: { model.setOverflow($0) }
      }
      ToolbarSeparator()
      HStack(spacing: 2) {
        Menu {
          Button("標準") { model.setNumberFormat(.general) }
          Button("数値（1234.00）") { model.setNumberFormat(.number(decimals: 2, grouping: false)) }
          Button("桁区切り（1,234）") { model.setNumberFormat(.number(decimals: 0, grouping: true)) }
          Button("通貨（¥1,234）") { model.setNumberFormat(.currency(decimals: 0)) }
          Button("パーセント（12%）") { model.setNumberFormat(.percent(decimals: 0)) }
        } label: {
          Text(Self.formatName(style.numberFormat))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .hoverLabel("表示形式")
        FormatToggle(title: "小数点以下の桁を増やす", text: "+.0", isOn: false) { model.changeDecimals(by: 1) }
        FormatToggle(title: "小数点以下の桁を減らす", text: "−.0", isOn: false) { model.changeDecimals(by: -1) }
      }
      ToolbarSeparator()
      HStack(spacing: 2) {
        Menu {
          Button("昇順（小さい順）") { model.sort(ascending: true) }
          Button("降順（大きい順）") { model.sort(ascending: false) }
        } label: {
          Image(systemName: "arrow.up.arrow.down")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .hoverLabel("選んだ行を、入力先のセルの列で並べ替える")
        FormatToggle(title: "書式をクリア", symbol: "eraser", isOn: false) { model.clearFormats() }
      }
    }
    .padding(.horizontal, 8)
    .padding(.vertical, 5)
  }

  static func verticalSymbol(_ alignment: KinkoCore.VerticalAlignment) -> String {
    switch alignment {
    case .top: "arrow.up.to.line"
    case .center: "arrow.down.and.line.horizontal.and.arrow.up"
    case .bottom: "arrow.down.to.line"
    }
  }

  /// 11 や 10.5
  static func sizeText(_ size: Double) -> String {
    size == size.rounded() ? String(Int(size)) : String(size)
  }

  static func formatName(_ format: NumberFormat) -> String {
    switch format {
    case .general: "標準"
    case .number(_, let grouping): grouping ? "桁区切り" : "数値"
    case .currency: "通貨"
    case .percent: "パーセント"
    }
  }
}
