import KinkoCore
import SwiftUI

/// 設定画面（⌘,）。金庫の守り方（この Mac 専用・Touch ID・間違えたときの削除）、開いている金庫のパスワードの変更、表示
struct SettingsView: View {
  @Environment(VaultSession.self) private var session
  enum Tab: String {
    case security
    case password
    case display
  }

  static let tabKey = "settingsTab"
  @AppStorage(SettingsView.tabKey) private var tab = Tab.security

  var body: some View {
    TabView(selection: $tab) {
      SecuritySettings()
        .tabItem { Label("セキュリティ", systemImage: "lock.shield") }
        .tag(Tab.security)
      PasswordSettings()
        .tabItem { Label("パスワード変更", systemImage: "key") }
        .tag(Tab.password)
      DisplaySettings()
        .tabItem { Label("表示", systemImage: "paintbrush") }
        .tag(Tab.display)
    }
    .frame(width: 480)
    .background(SettingsWindow.Tracker())
    .sheet(item: recoveryCode) { pending in
      RecoveryCodeView(code: pending.code)
    }
  }

  /// 設定画面で作り直したときの復旧コードは、設定画面の上に出す
  private var recoveryCode: Binding<VaultSession.PendingRecoveryCode?> {
    Binding(
      get: { session.pendingRecoveryCode.flatMap { $0.fromSettings ? $0 : nil } },
      set: { if $0 == nil { session.acknowledgeRecoveryCode() } })
  }
}

/// 見た目の設定。この Mac の Kinko 全体に効き、金庫を開いていなくても変えられる
private struct DisplaySettings: View {
  @AppStorage(SheetBackground.key) private var sheetBackground = SheetBackground.light

  var body: some View {
    Form {
      Section {
        Picker("ダークモードのときの表の背景", selection: $sheetBackground) {
          ForEach(SheetBackground.allCases, id: \.self) { Text($0.title) }
        }
        .pickerStyle(.radioGroup)
      } footer: {
        Text("白にすると、ダークモードでも表（セルと行・列の見出し）を Excel と同じ明るい見た目で表示します。ライトモードのときは常に白です。")
          .font(.callout)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .formStyle(.grouped)
    .frame(minHeight: 200)
  }
}

extension VaultSession.PendingRecoveryCode: Identifiable {
  var id: String { code.description }
}

/// 開いている金庫のパスワードを変える
private struct PasswordSettings: View {
  @Environment(VaultSession.self) private var session

  var body: some View {
    Group {
      if case .editing(let url) = session.phase {
        VStack(alignment: .leading, spacing: 12) {
          Text("「\(url.lastPathComponent)」のパスワードを変更").font(.headline)
          ChangePasswordForm()
        }
      } else {
        Text("金庫を開いているときに、その金庫のパスワードを変更できます。")
          .foregroundStyle(.secondary)
          .frame(maxWidth: .infinity, minHeight: 120)
      }
    }
    .padding(20)
  }
}

/// メニューの「パスワードを変更…」。設定画面のパスワードのタブを開く
struct ChangePasswordMenuButton: View {
  @Environment(\.openSettings) private var openSettings
  @AppStorage(SettingsView.tabKey) private var tab = SettingsView.Tab.security
  let isEnabled: Bool

  var body: some View {
    Button("パスワードを変更…") {
      tab = .password
      openSettings()
    }
    .disabled(!isEnabled)
  }
}
