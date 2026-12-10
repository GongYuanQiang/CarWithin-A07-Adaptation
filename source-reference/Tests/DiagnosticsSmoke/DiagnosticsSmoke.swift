import Foundation

/// 只在一次性的云端构建机运行：跨两个进程验证原有文件日志不会受界面 200 条上限影响。
/// 使用本轮构建的测试标记筛选记录，不删除已有日志，也不生成真实车辆或认证数据。
@main
enum DiagnosticsSmoke {
    static func main() async throws {
        let arguments = CommandLine.arguments
        guard arguments.count == 3, ["write", "read"].contains(arguments[1]) else {
            throw CheckFailure.invalidArguments
        }
        let prefix = "[QiYuanLink diagnostics test \(arguments[2])] "
        let expected = (0..<240).map { prefix + "step \($0)" }
        if arguments[1] == "write" {
            // 240 条超过设置页的显示数量；每条仍须经过同一个现有追加入口落盘。
            for line in expected { LocalDiagnosticLog.append(line) }
        }
        // export 在同一串行队列中排在所有 append 之后，回调后再读取，不靠睡眠猜测写入完成。
        let url: URL? = await withCheckedContinuation { continuation in
            LocalDiagnosticLog.export { continuation.resume(returning: $0) }
        }
        guard let url else { throw CheckFailure.exportFailed }
        let text = try String(contentsOf: url, encoding: .utf8)
        let actual = text.split(separator: "\n").map(String.init).filter { $0.hasPrefix(prefix) }
        guard actual == expected else { throw CheckFailure.missingOrReorderedEvents }
        print("\(arguments[1]): 240 条诊断事件完整、有序；包含第 1 条与第 240 条。")
    }

    /// 仅包含固定错误类别，测试失败时不回显文件中的其他日志内容。
    private enum CheckFailure: Error {
        case invalidArguments, exportFailed, missingOrReorderedEvents
    }
}
