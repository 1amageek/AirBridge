import ArgumentParser
import Foundation

/// 共通の接続オプション
/// ArgumentParser推奨: @OptionGroupで再利用可能な引数グループを定義
struct ConnectionOptions: ParsableArguments {
    @Option(name: .shortAndLong, help: ArgumentHelp(
        "SSH username for the connection.",
        discussion: "Defaults to current system user. Must be 1-32 characters.",
        valueName: "username"
    ))
    var user: String = NSUserName()

    @Option(name: .shortAndLong, help: ArgumentHelp(
        "Hostname for display purposes.",
        discussion: "Defaults to current system hostname. Must be 1-255 characters.",
        valueName: "hostname"
    ))
    var host: String = ProcessInfo.processInfo.hostName

    /// バリデーション
    mutating func validate() throws {
        // ユーザー名の検証
        guard !user.isEmpty else {
            throw ValidationError("Username cannot be empty")
        }

        guard user.count <= 32 else {
            throw ValidationError("Username must be 32 characters or less")
        }

        // ホスト名の検証
        guard !host.isEmpty else {
            throw ValidationError("Hostname cannot be empty")
        }

        guard host.count <= 255 else {
            throw ValidationError("Hostname must be 255 characters or less")
        }
    }
}

/// 共通のタイムアウトオプション
/// ArgumentParser推奨: @OptionGroupで再利用可能な引数グループを定義
struct TimeoutOptions: ParsableArguments {
    @Option(name: .long, help: ArgumentHelp(
        "Maximum time to wait for connection.",
        discussion: """
        Timeout range: 5-3600 seconds (5 seconds to 1 hour).
        Default: 300 seconds (5 minutes).
        """,
        valueName: "seconds"
    ))
    var timeout: Double = 300

    /// バリデーション
    mutating func validate() throws {
        guard timeout >= 5 && timeout <= 3600 else {
            throw ValidationError("Timeout must be between 5 and 3600 seconds")
        }
    }
}
