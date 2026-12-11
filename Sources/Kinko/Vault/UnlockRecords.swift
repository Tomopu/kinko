import Foundation
import KinkoCore

/// 金庫を開いた記録。金庫ごとに、この Mac の設定（UserDefaults）に置く。
/// 続けて間違えた回数（消す設定のため）と、最後にパスワードで開いた日時（Touch ID の期限のため）
struct UnlockRecords {
  let defaults: UserDefaults
  private static let eraseLimitKey = "eraseAfterFailedUnlocks"
  private static let attemptsKey = "unlockAttempts"
  private static let passwordUnlockedKey = "passwordUnlockedAt"

  /// パスワードを何回続けて間違えたら金庫のファイルを消すか。nil なら消さない
  var eraseLimit: Int? {
    get {
      let limit = defaults.integer(forKey: Self.eraseLimitKey)
      return limit > 0 ? limit : nil
    }
    nonmutating set { defaults.set(newValue ?? 0, forKey: Self.eraseLimitKey) }
  }

  var attempts: UnlockAttempts {
    get { defaults.data(forKey: Self.attemptsKey).flatMap { try? JSONDecoder().decode(UnlockAttempts.self, from: $0) } ?? UnlockAttempts() }
    nonmutating set { defaults.set(try? JSONEncoder().encode(newValue), forKey: Self.attemptsKey) }
  }

  /// 間違えた回数を読み替えて書き戻す
  func updateAttempts<T>(_ change: (inout UnlockAttempts) -> T) -> T {
    var attempts = attempts
    defer { self.attempts = attempts }
    return change(&attempts)
  }

  func recordPasswordUnlock(of id: String) {
    var dates = defaults.dictionary(forKey: Self.passwordUnlockedKey) ?? [:]
    dates[id] = Date()
    defaults.set(dates, forKey: Self.passwordUnlockedKey)
  }

  /// 最後にパスワードで開いた日時。記録がなければ大昔
  func lastPasswordUnlock(of id: String) -> Date {
    (defaults.dictionary(forKey: Self.passwordUnlockedKey)?[id] as? Date) ?? .distantPast
  }
}
