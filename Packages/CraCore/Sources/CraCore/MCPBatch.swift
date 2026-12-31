import Foundation

/// Each step runs against the same tab with its own permission checks and lease.
@MainActor
public enum MCPBatch {
    private static func textResult(_ texts: [String]) -> Any {
        func parse(_ text: String) -> Any {
            (try? JSONSerialization.jsonObject(with: Data(text.utf8), options: [.fragmentsAllowed])) ?? text
        }
        switch texts.count {
        case 0: return NSNull()
        case 1: return parse(texts[0])
        default: return texts.map(parse)
        }
    }

    static func fitReply(_ reply: [String: Any]) -> Data? {
        guard var result = reply["result"] as? [String: Any],
              var structured = result["structuredContent"] as? [String: Any],
              var rows = structured.removeValue(forKey: "steps") as? [[String: Any]],
              let original = result["content"] as? [[String: Any]] else { return nil }
        let id = reply["id"] ?? NSNull()
        func encode() -> Data? {
            try? MCPProtocol.encodeReply(MCPProtocol.result(id: id, value: result))
        }

        // Each step's `result` repeats its text in `content`: it goes first, so every status stays.
        for index in rows.indices { rows[index].removeValue(forKey: "result") }
        structured["steps"] = rows
        result["structuredContent"] = structured
        guard let withoutResults = encode() else { return nil }
        if withoutResults.count <= MCPProtocol.messageLimit { return withoutResults }

        // Keep all the content if only the index put the reply over the limit.
        structured.removeValue(forKey: "steps")
        result["structuredContent"] = structured.isEmpty ? nil : structured
        if let data = encode(), data.count <= MCPProtocol.messageLimit { return data }

        structured["steps"] = rows
        result["structuredContent"] = structured
        var remaining = withoutResults.count
        var content = original
        for text in [false, true] {
            var items: [(index: Int, size: Int, row: Int)] = []
            for (row, step) in rows.enumerated() {
                guard let start = step["contentStart"] as? Int, let count = step["contentCount"] as? Int else { continue }
                for index in start..<(start + count) where (original[index]["type"] as? String == "text") == text {
                    guard let data = try? MCPProtocol.encodeReply(content[index]) else { return nil }
                    items.append((index, data.count, row))
                }
            }
            // Only one array element changes, so its encoded byte delta is exact.
            for item in items.sorted(by: { $0.size > $1.size }) {
                let row = rows[item.row]
                guard let step = row["step"] as? Int, let tool = row["tool"] as? String else { return nil }
                let kind = text ? "Text" : "Image"
                let note = ["type": "text", "text": "\(step). \(tool): \(kind) omitted to keep the batch reply within 1 MiB."]
                guard let data = try? MCPProtocol.encodeReply(note) else { return nil }
                content[item.index] = note
                remaining += data.count - item.size
                if remaining <= MCPProtocol.messageLimit {
                    result["content"] = content
                    return encode()
                }
            }
        }
        for index in rows.indices { rows[index].removeValue(forKey: "structuredContent") }
        structured["steps"] = rows
        result["structuredContent"] = structured
        result["content"] = content
        return encode()
    }

    public static func run(_ steps: [[String: Any]], on id: UUID, compact: Bool = false, disabledTools: () -> Set<String>,
                           canContinue: () -> Bool, perform: (String, [String: Any]) async -> [String: Any]) async -> [String: Any] {
        var content: [[String: Any]] = []
        var rows: [[String: Any]] = []
        var failed = false
        var failedError: [String: Any]?
        for (index, step) in steps.enumerated() {
            let tool = step["tool"] as? String ?? ""
            let intermediate = compact && index < steps.count - 1
            let start = content.count
            var row: [String: Any] = ["step": index + 1, "tool": tool, "contentStart": start]
            defer {
                row["contentCount"] = content.count - start
                rows.append(row)
            }
            guard !failed, canContinue() else {
                row["status"] = "not_run"
                if compact && !failed {
                    failed = true
                    content.append(["type": "text", "text": "Stopped before step \(index + 1). Inspect the preceding outcomes before continuing."])
                }
                if !compact { content.append(["type": "text", "text": "\(index + 1). \(tool): not run"]) }
                continue
            }
            var stepArguments = step["arguments"] as? [String: Any] ?? [:]
            // A step naming another tab would act on this one: an agent that thought a batch spans tabs would type
            // into the wrong page. It is refused, not retargeted.
            let otherTab = (stepArguments["tabId"] as? String).map { UUID(uuidString: $0) != id } ?? (stepArguments["tabId"] != nil)
            stepArguments["tabId"] = id.uuidString
            let result: [String: Any]
            var ran = false
            let disabled = disabledTools().contains(tool)
            if otherTab {
                result = MCPError.content("This step names another tab. A batch runs on its own tab only: leave tabId out of its steps, or batch the other tab separately.", code: .invalidArgument)
            } else if !tool.hasPrefix("page_") || tool == "page_batch" {
                result = MCPError.content("\(tool) can't run in a batch: only this tab's page_ tools.", code: .invalidArgument)
            } else if disabled {
                result = MCPError.content("\(tool) can't run in a batch (it is turned off): only this tab's page_ tools.", code: .toolDisabled, setting: MCPSettings.setting(forDisabledTool: tool))
            } else if let problem = MCPProtocol.problem(name: tool, arguments: stepArguments) {
                result = MCPError.content(problem, code: .invalidArgument)
            } else {
                if intermediate, MCPProtocol.changeTools.contains(tool), stepArguments["changes"] == nil {
                    stepArguments["changes"] = false
                }
                ran = true
                result = await perform(tool, stepArguments)
            }
            failed = result["isError"] as? Bool == true
            let structured = result["structuredContent"] as? [String: Any]
            row["structuredContent"] = structured
            let input = structured?["input"] as? [String: Any]
            // A cancelled call may have acted before returning an error. Keep the error and stop.
            if failed {
                failedError = (structured?["error"] as? [String: Any]) ?? MCPError.payload(code: .failed)
                let unknown = input?["status"] as? String == "unknown" || (ran && input == nil && !canContinue())
                row["status"] = unknown ? "unknown" : "failed"
            } else {
                row["status"] = "succeeded"
            }
            if intermediate && !failed && stepArguments["changes"] as? Bool != true && structured?["blocker"] == nil {
                continue
            }
            var texts: [String] = []
            for item in result["content"] as? [[String: Any]] ?? [] {
                if item["type"] as? String == "text" {
                    let text = item["text"] as? String ?? ""
                    texts.append(text)
                    content.append(["type": "text", "text": "\(index + 1). \(tool)\(failed ? " failed" : ""): " + text])
                } else {
                    content.append(item)
                }
            }
            row["result"] = textResult(texts)
        }
        var structured: [String: Any] = ["steps": rows]
        if failed {
            structured["error"] = failedError ?? MCPError.payload(code: .failed)
        }
        return ["content": content, "isError": failed, "structuredContent": structured]
    }
}
