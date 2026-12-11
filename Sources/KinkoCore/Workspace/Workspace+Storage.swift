import Foundation

/// 金庫の中身を 1 つの平文にする形と、その読み戻し。
///
/// 形式 8（今の形）。全体が正しい JSON で、項目の順番と書き方はこのとおりに決めてある：
///
///   {"kinkoWorkspace":8,"metaLength":N,"meta":<N バイトの JSON>,"blobs":["<Base64>","<Base64>",…]}
///
/// - meta：フォルダとファイルの木。PDF などのバイト列の代わりに、blobs の何番目かを持つ
/// - blobs：バイト列を 1 つずつ Base64 にした文字列
///
/// 速さのため、読むときは JSON 全体を解析しない。決まった位置から meta だけを JSON として読み、
/// blobs はそれぞれの長さ（meta に書いてある）で切り出して Base64 から戻す。
/// 全体を正しい JSON にしているのは、古い版のアプリ（形式 7 まで）のため。古い版は先頭の形式の番号を読み、
/// 「新しすぎる形式」として開かずに止まる。JSON として読めない平文だと、古い版は v0.1 の文字だけの金庫とみなして開き、
/// 保存すると中身を壊してしまう。
///
/// 形式 1〜7 は、木全体を 1 つの JSON にしていた（バイト列も JSON の中の Base64 の文字列）。
/// 中身が大きいと、その JSON の組み立てと解析に時間がかかっていた（100 MB で 0.5 秒ずつ）
extension Workspace {
  /// 形式 8 の平文の先頭。この並びで始まるものだけを速い読み方で読む
  static let storagePrefix = Data(#"{"kinkoWorkspace":8,"metaLength":"#.utf8)

  public func encoded() throws -> Data {
    var blobs: [Data] = []
    let storedItems = items.map { StoredItem($0, blobs: &blobs) }
    let encodedBlobs = blobs.map { $0.base64EncodedData() }
    let metaJSON = try JSONEncoder().encode(StoredMeta(items: storedItems, blobLengths: encodedBlobs.map(\.count)))

    var out = Data()
    out.reserveCapacity(metaJSON.count + encodedBlobs.reduce(64) { $0 + $1.count + 3 })
    out.append(Self.storagePrefix)
    out.append(Data(String(metaJSON.count).utf8))
    out.append(Data(#","meta":"#.utf8))
    out.append(metaJSON)
    out.append(Data(#","blobs":["#.utf8))
    for (index, blob) in encodedBlobs.enumerated() {
      if index > 0 { out.append(UInt8(ascii: ",")) }
      out.append(UInt8(ascii: "\""))
      out.append(blob)
      out.append(UInt8(ascii: "\""))
    }
    out.append(Data("]}".utf8))
    return out
  }

  /// 復号した平文からワークスペースを作る。
  /// v0.1 の金庫は平文がただのテキストなので、1 つのファイルとして取り込む
  public static func decode(_ plaintext: Data) throws -> Workspace {
    if plaintext.isEmpty { return Workspace() }
    if plaintext.starts(with: storagePrefix) { return try decodeStorage(plaintext) }
    guard let probe = try? JSONDecoder().decode(VersionProbe.self, from: plaintext) else {
      return Workspace(items: [.file("メモ.txt", text: String(decoding: plaintext, as: UTF8.self))])
    }
    // 知らない新しい形式を開いて保存すると、知らない中身（古い版にとっての表など）を落として壊すので開かない
    guard (1...currentVersion).contains(probe.kinkoWorkspace) else {
      throw WorkspaceError.unsupportedVersion(probe.kinkoWorkspace)
    }
    // 形式 8 はいつも決まった並びで書くので、そうでないものは壊れている
    guard probe.kinkoWorkspace < 8 else { throw WorkspaceError.corrupted }
    var workspace = try JSONDecoder().decode(Workspace.self, from: plaintext)
    // 次に保存するときは今の形式で書く。古い版のアプリはこれを開かなくなり、新しい中身を消さずに済む
    workspace.kinkoWorkspace = currentVersion
    return workspace
  }

  private static func decodeStorage(_ plaintext: Data) throws -> Workspace {
    var reader = StorageReader(plaintext, at: storagePrefix.count)
    let metaLength = try reader.readNumber()
    try reader.expect(#","meta":"#)
    let meta = try JSONDecoder().decode(StoredMeta.self, from: try reader.read(metaLength))
    try reader.expect(#","blobs":["#)
    var blobs: [Data] = []
    blobs.reserveCapacity(meta.blobLengths.count)
    for (index, length) in meta.blobLengths.enumerated() {
      if index > 0 { try reader.expect(",") }
      try reader.expect("\"")
      guard let blob = Data(base64Encoded: try reader.read(length)) else { throw WorkspaceError.corrupted }
      blobs.append(blob)
      try reader.expect("\"")
    }
    try reader.expect("]}")
    guard reader.isAtEnd else { throw WorkspaceError.corrupted }
    return Workspace(items: try meta.items.map { try $0.item(blobs: blobs) })
  }

  private struct VersionProbe: Decodable {
    var kinkoWorkspace: Int
  }
}

/// 形式 8 の木。WorkspaceItem と同じだが、バイト列の代わりに blobs の番号を持つ
private struct StoredMeta: Codable {
  var items: [StoredItem]
  /// blobs のそれぞれの Base64 の長さ（読むときに切り出す位置を知るため）
  var blobLengths: [Int]
}

private struct StoredItem: Codable {
  var id: UUID
  var name: String
  var children: [StoredItem]?
  var text: String
  var sheet: Workbook?
  var blob: Int?

  /// バイト列は blobs に移し、その番号を持つ
  init(_ item: WorkspaceItem, blobs: inout [Data]) {
    id = item.id
    name = item.name
    children = item.children?.map { StoredItem($0, blobs: &blobs) }
    text = item.text
    sheet = item.sheet
    if let data = item.data {
      blob = blobs.count
      blobs.append(data)
    }
  }

  func item(blobs: [Data]) throws -> WorkspaceItem {
    var data: Data?
    if let blob {
      guard blobs.indices.contains(blob) else { throw WorkspaceError.corrupted }
      data = blobs[blob]
    }
    return WorkspaceItem(
      id: id, name: name, children: try children?.map { try $0.item(blobs: blobs) }.sortedForDisplay(), text: text, sheet: sheet,
      data: data)
  }
}

/// 形式 8 の平文を前から順に読む。決まった並びでなければ corrupted
private struct StorageReader {
  private let data: Data
  private var offset: Int

  init(_ data: Data, at offset: Int) {
    self.data = data
    self.offset = data.startIndex + offset
  }

  var isAtEnd: Bool { offset == data.endIndex }

  mutating func read(_ count: Int) throws -> Data {
    guard count >= 0, data.endIndex - offset >= count else { throw WorkspaceError.corrupted }
    defer { offset += count }
    return data.subdata(in: offset..<(offset + count))
  }

  mutating func expect(_ text: String) throws {
    guard try read(text.utf8.count) == Data(text.utf8) else { throw WorkspaceError.corrupted }
  }

  /// 0〜9 の並びを数として読む（長すぎるものは断る）
  mutating func readNumber() throws -> Int {
    var value = 0
    var digits = 0
    while offset < data.endIndex, (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(data[offset]) {
      guard digits < 15 else { throw WorkspaceError.corrupted }
      value = value * 10 + Int(data[offset] - UInt8(ascii: "0"))
      digits += 1
      offset += 1
    }
    guard digits > 0 else { throw WorkspaceError.corrupted }
    return value
  }
}
