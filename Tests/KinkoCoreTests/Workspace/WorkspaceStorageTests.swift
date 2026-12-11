import Foundation
import Testing

@testable import KinkoCore

@Suite("金庫の中身の平文（形式 8）")
struct WorkspaceStorageTests {
  /// フォルダの中の PDF（0〜255 のすべてのバイトを含む）、表、メモ、空のフォルダがある金庫
  private func sample() -> Workspace {
    var sheet = Sheet(name: "Sheet1")
    sheet[CellAddress("A1")!] = "=1+2"
    let pdf = Data((0...255).map(UInt8.init) + Array("%PDF-1.7 本文".utf8))
    return Workspace(items: [
      .folder("資料", children: [.pdf("説明.pdf", data: pdf), .pdf("空.pdf", data: Data([0]))]),
      .folder("空のフォルダ"),
      .sheet("家計簿.xlsx", workbook: Workbook(sheets: [sheet])),
      .file("メモ.md", text: "# 見出し\n\"引用符\" と \\ も入る"),
    ])
  }

  @Test("書いて読み戻すと元に戻る（バイト列・表・入れ子のフォルダも）")
  func roundTrip() throws {
    // Given
    let workspace = sample()

    // When
    let decoded = try Workspace.decode(workspace.encoded())

    // Then
    #expect(decoded == workspace)
  }

  @Test("空の金庫や、バイト列のない金庫も読み戻せる")
  func roundTripWithoutBlobs() throws {
    // Given
    let empty = Workspace()
    let textOnly = Workspace(items: [.file("a.txt", text: "本文")])

    // When / Then
    #expect(try Workspace.decode(empty.encoded()) == empty)
    #expect(try Workspace.decode(textOnly.encoded()) == textOnly)
  }

  /// 古い版は JSON として読めない平文を v0.1 の文字の金庫とみなし、保存すると壊すので、正しい JSON にしてある
  @Test("全体が正しい JSON で、古い版が読む形式の番号は 8（古い版は新しすぎるとして開かない）")
  func oldAppsSeeVersion8() throws {
    // Given
    let encoded = try sample().encoded()

    // When
    let json = try JSONSerialization.jsonObject(with: encoded) as? [String: Any]

    // Then
    #expect(json?["kinkoWorkspace"] as? Int == 8)
    #expect((json?["blobs"] as? [String])?.count == 2)
  }

  @Test("形式 7 まで（木全体を 1 つの JSON にした形）も読め、次に保存するときは形式 8 で書く")
  func readsVersion7() throws {
    // Given: 0.16 までのアプリと同じ書き方
    var old = sample()
    old.kinkoWorkspace = 7
    let legacy = try JSONEncoder().encode(old)

    // When
    let decoded = try Workspace.decode(legacy)

    // Then
    #expect(decoded.items == old.items)
    #expect(decoded.kinkoWorkspace == 8)
    #expect(try decoded.encoded().starts(with: Workspace.storagePrefix))
  }

  @Test("途中で切れた・長さが合わない・番号が範囲外・後ろに余分があるものは、壊れているとして断る")
  func rejectsCorruption() throws {
    // Given
    let encoded = try sample().encoded()
    let text = String(decoding: encoded, as: UTF8.self)
    let cases: [Data] = [
      encoded.prefix(encoded.count - 1),
      encoded.prefix(Workspace.storagePrefix.count + 3),
      encoded + Data(" ".utf8),
      Data(text.replacingOccurrences(of: #""blob":1"#, with: #""blob":5"#).utf8),
      Data(text.replacingOccurrences(of: "\"metaLength\":", with: "\"metaLength\":9").utf8),
      Data(#"{"kinkoWorkspace":8,"items":[]}"#.utf8),
    ]

    // When / Then
    for data in cases {
      #expect(throws: WorkspaceError.corrupted) { try Workspace.decode(data) }
    }
  }
}
