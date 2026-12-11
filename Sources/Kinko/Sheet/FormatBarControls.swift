import KinkoCore
import SwiftUI

/// 書式バーのまとまりの間の縦線。大きさは FlowLayout が決める（行の端に来たときは大きさ 0 にして隠す）
struct ToolbarSeparator: View {
  var body: some View {
    Rectangle()
      .fill(Color(nsColor: .separatorColor))
      .layoutValue(key: IsSeparator.self, value: true)
  }
}

private struct IsSeparator: LayoutValueKey {
  static let defaultValue = false
}

/// 子を左から並べ、幅が足りなくなったら次の行へ送る。縦線（ToolbarSeparator）は、前後のまとまりが同じ行に並ぶときだけ出す
struct FlowLayout: Layout {
  var spacing: CGFloat
  var lineSpacing: CGFloat

  private struct Item {
    var index: Int
    var size: CGSize
    var isSeparator = false
  }

  private func rows(for width: CGFloat, subviews: Subviews) -> [[Item]] {
    var rows: [[Item]] = [[]]
    var x: CGFloat = 0
    var separator: Int?
    for (index, subview) in subviews.enumerated() {
      if subview[IsSeparator.self] {
        separator = index
        continue
      }
      let size = subview.sizeThatFits(.unspecified)
      let separatorWidth: CGFloat = separator == nil ? 0 : 1 + spacing
      if x > 0, x + separatorWidth + size.width > width {
        rows.append([])
        x = 0
      } else if let separator, x > 0 {
        rows[rows.count - 1].append(Item(index: separator, size: CGSize(width: 1, height: 0), isSeparator: true))
        x += separatorWidth
      }
      separator = nil
      rows[rows.count - 1].append(Item(index: index, size: size))
      x += size.width + spacing
    }
    return rows
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let width = proposal.width ?? .infinity
    let rows = rows(for: width, subviews: subviews)
    let height = rows.map { $0.map(\.size.height).max() ?? 0 }.reduce(0, +) + lineSpacing * CGFloat(max(0, rows.count - 1))
    let widest = rows.map { row in row.map(\.size.width).reduce(0, +) + spacing * CGFloat(max(0, row.count - 1)) }.max() ?? 0
    return CGSize(width: width.isFinite ? width : widest, height: height)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    var placed = Set<Int>()
    var y = bounds.minY
    for row in rows(for: bounds.width, subviews: subviews) {
      let height = row.map(\.size.height).max() ?? 0
      var x = bounds.minX
      for item in row {
        // 縦線は行の高さより少し短くする
        let size = item.isSeparator ? CGSize(width: 1, height: max(0, height - 8)) : item.size
        subviews[item.index].place(at: CGPoint(x: x, y: y + (height - size.height) / 2), proposal: ProposedViewSize(size))
        placed.insert(item.index)
        x += size.width + spacing
      }
      y += height + lineSpacing
    }
    // 行の端に来て出さない縦線は、大きさ 0 で置く
    for index in subviews.indices where !placed.contains(index) {
      subviews[index].place(at: bounds.origin, proposal: .zero)
    }
  }
}

/// 書式バーのボタン。オンのときは背景に色を付ける
struct FormatToggle: View {
  let title: String
  var symbol: String?
  var text: String?
  let isOn: Bool
  let action: () -> Void

  init(title: String, symbol: String, isOn: Bool, action: @escaping () -> Void) {
    self.title = title
    self.symbol = symbol
    self.isOn = isOn
    self.action = action
  }

  init(title: String, text: String, isOn: Bool, action: @escaping () -> Void) {
    self.title = title
    self.text = text
    self.isOn = isOn
    self.action = action
  }

  var body: some View {
    Button(action: action) {
      Group {
        if let symbol {
          Image(systemName: symbol)
        } else {
          Text(text ?? "").font(.system(size: 11, weight: .medium).monospacedDigit())
        }
      }
      .frame(width: 26, height: 22)
      .background(isOn ? Color.accentColor.opacity(0.22) : .clear, in: RoundedRectangle(cornerRadius: 5))
      .contentShape(Rectangle())
    }
    .buttonStyle(.borderless)
    .hoverLabel(title)
    .accessibilityLabel(title)
  }
}

/// 今の選択肢のアイコンと ▾ を出し、押すと選択肢のアイコンを横に並べた小窓を出す（Google スプレッドシートと同じ形）。
/// selected が nil（標準）のときは、icon に nil を渡したアイコンを出し、どれも選んでいない形にする
struct OptionMenu<Option: Hashable, Icon: View>: View {
  let title: String
  let options: [Option]
  let selected: Option?
  let name: (Option) -> String
  @ViewBuilder let icon: (Option?) -> Icon
  let apply: (Option) -> Void

  @State private var isShowing = false

  var body: some View {
    Button {
      isShowing = true
    } label: {
      HStack(spacing: 2) {
        icon(selected)
        Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)).foregroundStyle(.secondary)
      }
      .frame(height: 22)
      .padding(.horizontal, 4)
      .background(isShowing ? Color.primary.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 5))
      .contentShape(Rectangle())
    }
    .buttonStyle(.borderless)
    .hoverLabel(title)
    .accessibilityLabel(title)
    .popover(isPresented: $isShowing, arrowEdge: .bottom) {
      OptionPalette(options: options, selected: selected, name: name, icon: { icon($0) }) { option in
        apply(option)
        isShowing = false
      }
    }
  }
}

/// OptionMenu の小窓の中身。選んでいるものに色を付ける
struct OptionPalette<Option: Hashable, Icon: View>: View {
  let options: [Option]
  let selected: Option?
  let name: (Option) -> String
  @ViewBuilder let icon: (Option) -> Icon
  let apply: (Option) -> Void

  var body: some View {
    HStack(spacing: 4) {
      ForEach(options, id: \.self) { option in
        Button {
          apply(option)
        } label: {
          icon(option)
            .frame(width: 32, height: 28)
            .background(option == selected ? Color.accentColor.opacity(0.22) : .clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .hoverLabel(name(option))
        .accessibilityLabel(name(option))
      }
    }
    .padding(6)
  }
}

/// 折り返しの 3 つのアイコン。SF Symbols にちょうどよいものがないので線で描く
struct OverflowIcon: View {
  let overflow: SheetEditorModel.TextOverflow

  var body: some View {
    Canvas { context, size in
      let w = size.width, h = size.height
      var lines = Path()
      var arrow = Path()
      switch overflow {
      case .overflow:
        // セルの右端の線を、矢印が突き抜ける
        lines.move(to: CGPoint(x: w * 0.2, y: h * 0.15))
        lines.addLine(to: CGPoint(x: w * 0.2, y: h * 0.85))
        lines.move(to: CGPoint(x: w * 0.55, y: h * 0.15))
        lines.addLine(to: CGPoint(x: w * 0.55, y: h * 0.85))
        arrow.move(to: CGPoint(x: w * 0.3, y: h * 0.5))
        arrow.addLine(to: CGPoint(x: w * 0.9, y: h * 0.5))
        arrow.move(to: CGPoint(x: w * 0.75, y: h * 0.35))
        arrow.addLine(to: CGPoint(x: w * 0.9, y: h * 0.5))
        arrow.addLine(to: CGPoint(x: w * 0.75, y: h * 0.65))
      case .wrap:
        // 右端の線の手前で折り返して、次の行へ戻る
        lines.move(to: CGPoint(x: w * 0.15, y: h * 0.15))
        lines.addLine(to: CGPoint(x: w * 0.15, y: h * 0.85))
        lines.move(to: CGPoint(x: w * 0.85, y: h * 0.15))
        lines.addLine(to: CGPoint(x: w * 0.85, y: h * 0.85))
        arrow.move(to: CGPoint(x: w * 0.28, y: h * 0.3))
        arrow.addLine(to: CGPoint(x: w * 0.55, y: h * 0.3))
        arrow.addArc(center: CGPoint(x: w * 0.55, y: h * 0.5), radius: h * 0.2, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
        arrow.addLine(to: CGPoint(x: w * 0.32, y: h * 0.7))
        arrow.move(to: CGPoint(x: w * 0.45, y: h * 0.57))
        arrow.addLine(to: CGPoint(x: w * 0.32, y: h * 0.7))
        arrow.addLine(to: CGPoint(x: w * 0.45, y: h * 0.83))
      case .clip:
        // 両端の線の間で止まる
        lines.move(to: CGPoint(x: w * 0.15, y: h * 0.15))
        lines.addLine(to: CGPoint(x: w * 0.15, y: h * 0.85))
        lines.move(to: CGPoint(x: w * 0.85, y: h * 0.15))
        lines.addLine(to: CGPoint(x: w * 0.85, y: h * 0.85))
        arrow.move(to: CGPoint(x: w * 0.15, y: h * 0.5))
        arrow.addLine(to: CGPoint(x: w * 0.85, y: h * 0.5))
      }
      let style = StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
      context.stroke(lines, with: .foreground, style: style)
      context.stroke(arrow, with: .foreground, style: style)
    }
    .frame(width: 18, height: 16)
  }
}

/// 色を選ぶボタン。押すと色見本を出す。下の線が今の色
struct ColorButton<Label: View>: View {
  let title: String
  let current: CellColor?
  let palette: [String]
  let noneLabel: String
  let apply: (CellColor?) -> Void
  @ViewBuilder let label: () -> Label

  @State private var isShowing = false

  var body: some View {
    Button {
      isShowing = true
    } label: {
      VStack(spacing: 1) {
        label()
        RoundedRectangle(cornerRadius: 1)
          .fill(current.map { Color(nsColor: $0.nsColor) } ?? Color.secondary.opacity(0.35))
          .frame(width: 16, height: 3)
      }
      .frame(width: 28, height: 24)
      .contentShape(Rectangle())
    }
    .buttonStyle(.borderless)
    .hoverLabel(title)
    .accessibilityLabel(title)
    .popover(isPresented: $isShowing) {
      VStack(alignment: .leading, spacing: 10) {
        Text(title).font(.headline)
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(24), spacing: 6), count: 6), spacing: 6) {
          ForEach(palette, id: \.self) { hex in
            let color = CellColor(hex: hex)!
            Button {
              apply(color)
              isShowing = false
            } label: {
              RoundedRectangle(cornerRadius: 5)
                .fill(Color(nsColor: color.nsColor))
                .frame(width: 24, height: 24)
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.primary.opacity(current == color ? 0.9 : 0.15), lineWidth: current == color ? 2 : 1))
            }
            .buttonStyle(.plain)
          }
        }
        Button(noneLabel) {
          apply(nil)
          isShowing = false
        }
      }
      .padding(14)
    }
  }
}
