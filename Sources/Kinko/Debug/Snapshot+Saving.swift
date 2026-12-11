#if DEBUG
import Foundation
import KinkoCore

extension Snapshot {
  /// 裏での保存：保存中も画面のスレッドが止まらないこと、保存中に変えた分が未保存として残ること、
  /// 書いた金庫を開き直すと中身が同じこと、100 MB の金庫を開く・保存する時間
  static func checkSaving() {
    let url = FileManager.default.temporaryDirectory.appending(path: "kinko-saving-\(UUID().uuidString).kinko")
    defer { try? FileManager.default.removeItem(at: url) }
    guard let vault = try? UnlockedVault.create(password: "pw", parameters: KDFParameters(memoryKiB: 8, iterations: 1)) else {
      return print("snapshot: saving vault not created")
    }
    var items: [WorkspaceItem] = (0..<10).map { index in
      var bytes = Data(count: 10 * 1024 * 1024)
      bytes.withUnsafeMutableBytes { arc4random_buf($0.baseAddress!, $0.count) }
      return .pdf("資料\(index).pdf", data: bytes)
    }
    let note = WorkspaceItem.file("メモ.md", text: "最初")
    items.append(note)
    let session = VaultSession(defaults: UserDefaults(suiteName: "kinko-snapshot-saving")!)
    session.previewEditing(url, vault: vault, workspace: Workspace(items: items))

    // 保存を始めても、呼び出しはすぐ戻る。保存中に変えた分は未保存のまま残る
    session.setText("保存の前", of: note.id)
    var started = Date()
    let task = Task { await session.saveNow() }
    let returnedIn = Date().timeIntervalSince(started)
    // 保存が中身の写しを取って書き始めてから変える
    while !session.isSaving { RunLoop.main.run(until: Date().addingTimeInterval(0.001)) }
    session.setText("保存の途中で変えた", of: note.id)
    var saved = false
    wait { saved = await task.value }
    let firstSave = Date().timeIntervalSince(started)
    let stillDirty = session.isDirty
    let firstContent = (try? Data(contentsOf: url)).flatMap { try? UnlockedVault.open($0, password: "pw").plaintext }
      .flatMap { try? Workspace.decode($0) }?.item(note.id)?.text
    started = Date()
    wait { _ = await session.saveNow() }
    let secondSave = Date().timeIntervalSince(started)

    // 開き直す（鍵の導出は最小にしてあるので、測るのは読み込み・復号・中身の読み戻し）
    started = Date()
    let reopened = (try? Data(contentsOf: url)).flatMap { try? UnlockedVault.open($0, password: "pw").plaintext }.flatMap { try? Workspace.decode($0) }
    let openTime = Date().timeIntervalSince(started)
    let same = reopened?.item(note.id)?.text == "保存の途中で変えた" && reopened?.items.count == 11
    print(
      "snapshot: saving returnedIn=\(String(format: "%.3f", returnedIn)) saved=\(saved) dirtyAfterEditDuringSave=\(stillDirty)"
        + " firstHasOldText=\(firstContent == "保存の前")"
        + " cleanAfterSecond=\(!session.isDirty) reopenedSame=\(same)"
        + " times save=\(String(format: "%.2f", firstSave))/\(String(format: "%.2f", secondSave)) open=\(String(format: "%.2f", openTime))")
  }
}
#endif
