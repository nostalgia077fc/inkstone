import AppKit
import SwiftUI

/// Why the store couldn't be opened, and where its files are.
struct StoreFailure {
    let storeURL: URL
    let message: String

    var folder: URL { storeURL.deletingLastPathComponent() }
    var backups: URL { folder.appending(path: "Backups") }

    /// Copies the store (with its write-ahead log) and the Backups folder into a new folder inside
    /// `destination`. Returns the new folder.
    func copyData(to destination: URL) throws -> URL {
        let fileManager = FileManager.default
        let stamp = ISO8601DateFormatter().string(from: .now).replacingOccurrences(of: ":", with: "-")
        let target = destination.appending(path: "Inkstone-data-\(stamp)")
        try fileManager.createDirectory(at: target, withIntermediateDirectories: true)
        for suffix in ["", "-wal", "-shm"] {
            let source = URL(filePath: storeURL.path + suffix)
            if fileManager.fileExists(atPath: source.path) {
                try fileManager.copyItem(at: source, to: target.appending(path: source.lastPathComponent))
            }
        }
        if fileManager.fileExists(atPath: backups.path) {
            try fileManager.copyItem(at: backups, to: target.appending(path: "Backups"))
        }
        return target
    }
}

/// Shown instead of the app when the store couldn't be opened. Nothing touches the store this launch;
/// the author can copy their data out and quit.
struct StoreFailureView: View {
    let failure: StoreFailure
    @State private var copied: URL?
    @State private var copyError: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Label("打不开数据库", systemImage: "exclamationmark.triangle.fill")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.orange)
                Text("Inkstone 这次没能打开保存作品的数据库，所以没有加载任何内容。你的数据没有被删除，也没有被改动：数据库文件还在原处，每次升级数据结构前做的备份也在旁边的 Backups 文件夹里。")
                Text("建议先把数据复制一份到安全的地方。如果刚刚换过 Inkstone 的版本（特别是换回了旧版本），装回之前用的那一版，通常就能正常打开。")
                    .foregroundStyle(.secondary)

                HStack {
                    Button("复制数据到…", action: copyData)
                        .buttonStyle(.borderedProminent)
                    Button("在访达中显示") {
                        NSWorkspace.shared.activateFileViewerSelecting([failure.storeURL])
                    }
                    Spacer()
                    Button("退出 Inkstone") { NSApp.terminate(nil) }
                }

                if let copied {
                    HStack {
                        Label("已复制到「\(copied.lastPathComponent)」", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Button("显示") { NSWorkspace.shared.activateFileViewerSelecting([copied]) }
                            .controlSize(.small)
                    }
                }
                if let copyError {
                    Label(copyError, systemImage: "xmark.octagon.fill")
                        .foregroundStyle(.red)
                        .textSelection(.enabled)
                }

                GroupBox {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(verbatim: failure.message)
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        HStack {
                            Button("拷贝错误信息") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(failure.message, forType: .string)
                            }
                            .controlSize(.small)
                            Link("到 GitHub 报告问题", destination: URL(string: "https://github.com/nostalgia077fc/inkstone/issues")!)
                                .controlSize(.small)
                        }
                    }
                } label: {
                    Text("错误信息")
                }
            }
            .frame(maxWidth: 620, alignment: .leading)
            .padding(32)
            .frame(maxWidth: .infinity)
        }
        .frame(minWidth: 560, minHeight: 420)
    }

    private func copyData() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = String(localized: "复制到这里")
        panel.message = String(localized: "选一个文件夹，Inkstone 会在里面新建一个文件夹，放数据库和全部备份。")
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        let access = destination.startAccessingSecurityScopedResource()
        defer { if access { destination.stopAccessingSecurityScopedResource() } }
        do {
            copied = try failure.copyData(to: destination)
            copyError = nil
        } catch {
            copyError = String(localized: "复制失败：\(error.localizedDescription)")
        }
    }
}
