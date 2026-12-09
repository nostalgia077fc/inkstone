import InkstoneKit
import SwiftData
import SwiftUI

/// Settings ▸ 价格: where prices come from, and every configured model with the price it gets.
struct PriceSettings: View {
    @Query(sort: \ProviderConfig.sortIndex) private var providers: [ProviderConfig]
    @State private var book = PriceBook.shared
    @State private var editing: EditTarget?

    private struct EditTarget: Identifiable {
        let model: String
        var id: String { model }
    }

    var body: some View {
        Form {
            Section {
                LabeledContent("来源") {
                    Text("LiteLLM 公开价格表，每周自动更新")
                }
                LabeledContent("状态") {
                    HStack(spacing: 8) {
                        if book.isUpdating {
                            ProgressView().controlSize(.small)
                            Text("正在更新…")
                        } else if let table = book.table {
                            Text("\(table.models.count) 个模型 · 更新于 \(table.fetchedAt.formatted(date: .numeric, time: .shortened))")
                                .lineLimit(1)
                                .fixedSize()
                        } else {
                            Text("还没有下载").foregroundStyle(.secondary)
                        }
                        Button("立即更新") { Task { await book.refresh() } }
                            .disabled(book.isUpdating)
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
                if let error = book.lastError {
                    Text("更新失败：\(error)").foregroundStyle(.red).font(.caption)
                }
            } header: {
                Text("价格表")
            } footer: {
                Text("费用都是估算：按回复记录的 token 数和这里的单价计算，可能和账单有出入（例如汇率、优惠、批量价）。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            ForEach(providers) { provider in
                Section(provider.name) {
                    if provider.models.isEmpty {
                        Text("还没有模型").foregroundStyle(.secondary)
                    }
                    ForEach(provider.models, id: \.self) { model in
                        row(model)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .sheet(item: $editing) { target in
            PriceEditor(model: target.model, book: book)
        }
    }

    private func row(_ model: String) -> some View {
        let match = book.price(for: model)
        return LabeledContent {
            HStack(spacing: 8) {
                switch match?.source {
                case .manual?: Text("手动").font(.caption).foregroundStyle(.orange)
                case let .litellm(key)?: Text(key).font(.caption).foregroundStyle(.tertiary).lineLimit(1)
                case nil: Text("未找到").font(.caption).foregroundStyle(.secondary)
                }
                Button(match == nil ? "填写…" : "修改…") { editing = EditTarget(model: model) }
                    .controlSize(.small)
            }
        } label: {
            Text(model)
            if let match {
                Text(PriceFormat.unitLine(match.price))
            }
        }
    }
}

/// Manual price for one model, in dollars per million tokens.
private struct PriceEditor: View {
    let model: String
    let book: PriceBook
    @Environment(\.dismiss) private var dismiss
    @State private var input = ""
    @State private var output = ""
    @State private var cacheRead = ""
    @State private var cacheWrite = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(model).font(.headline)
            Text("单位：美元 / 百万 tokens。缓存价格留空表示和输入同价。")
                .font(.caption)
                .foregroundStyle(.secondary)
            Form {
                TextField("输入", text: $input)
                TextField("输出", text: $output)
                TextField("缓存读取", text: $cacheRead)
                TextField("缓存写入", text: $cacheWrite)
            }
            .formStyle(.columns)
            HStack {
                if book.overrides[model.lowercased()] != nil {
                    Button("恢复为价格表", role: .destructive) {
                        book.setOverride(nil, for: model)
                        dismiss()
                    }
                }
                Spacer()
                Button("取消") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("保存") {
                    book.setOverride(parsed, for: model)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(parsed == nil)
            }
        }
        .padding(20)
        .frame(width: 360)
        .onAppear {
            guard let price = book.price(for: model)?.price else { return }
            input = Self.text(price.input)
            output = Self.text(price.output)
            cacheRead = price.cacheRead.map(Self.text) ?? ""
            cacheWrite = price.cacheWrite.map(Self.text) ?? ""
        }
    }

    private static func text(_ perToken: Double) -> String {
        String(PriceFormat.perMillion(perToken).dropFirst())
    }

    private static func value(_ text: String) -> Double? {
        Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "$", with: "")).map { $0 / 1_000_000 }
    }

    private var parsed: ModelPrice? {
        guard let input = Self.value(input), let output = Self.value(output) else { return nil }
        let existing = book.table?.price(for: model)?.price
        return ModelPrice(input: input, output: output,
                          cacheRead: cacheRead.isEmpty ? nil : Self.value(cacheRead),
                          cacheWrite: cacheWrite.isEmpty ? nil : Self.value(cacheWrite),
                          contextWindow: existing?.contextWindow)
    }
}
