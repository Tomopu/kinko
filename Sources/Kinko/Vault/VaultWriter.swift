import Foundation
import KinkoCore

/// 金庫のファイルへの書き込み。中身を平文にする・暗号化する・書く、の重い部分を画面のスレッドの外で行う。
/// actor なので書き込みは 1 つずつ順番に行われ、裏での保存と鍵の作り直しが重なって古い鍵の版で上書きすることがない
actor VaultWriter {
  func write(_ workspace: Workspace, with vault: UnlockedVault, to url: URL) throws {
    // .atomic は一時ファイルに書いてから置き換える。一時ファイルの中身も暗号文なので平文は残らない。
    // 途中でアプリが終わっても、元のファイルはそのまま残る
    try vault.seal(workspace.encoded()).write(to: url, options: .atomic)
  }
}
