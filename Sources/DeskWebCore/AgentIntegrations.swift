import Foundation

/// Hooks do Claude Code em `~/.claude/settings.json` que avisam o DeskWeb.
public enum ClaudeHooks {
    /// Eventos que mudam o que aparece na mesa.
    public static let events = ["SessionStart", "UserPromptSubmit", "PreToolUse", "Notification", "Stop", "SessionEnd"]
    /// Marca que identifica os hooks do DeskWeb (o nome do script).
    public static let marker = "deskweb-hook"

    /// Comando de shell que chama o script (o caminho tem espaço: "Application Support").
    public static func command(script: String) -> String {
        "\"\(script)\""
    }

    /// Acrescenta os hooks do DeskWeb, trocando os que já existiam (instalar de novo não duplica).
    /// Mantém todo o resto do arquivo.
    public static func install(into settings: [String: Any], script: String) -> [String: Any] {
        var settings = remove(from: settings)
        var hooks = settings["hooks"] as? [String: Any] ?? [:]
        for event in events {
            var groups = hooks[event] as? [[String: Any]] ?? []
            var group: [String: Any] = ["hooks": [["type": "command", "command": command(script: script), "timeout": 5]]]
            if event == "PreToolUse" { group["matcher"] = "*" }
            groups.append(group)
            hooks[event] = groups
        }
        settings["hooks"] = hooks
        return settings
    }

    /// Tira só os hooks do DeskWeb; grupos e eventos que ficarem vazios saem também.
    public static func remove(from settings: [String: Any]) -> [String: Any] {
        var settings = settings
        guard var hooks = settings["hooks"] as? [String: Any] else { return settings }
        for (event, value) in hooks {
            guard let groups = value as? [[String: Any]] else { continue }
            let kept: [[String: Any]] = groups.compactMap { group in
                guard let list = group["hooks"] as? [[String: Any]] else { return group }
                let others = list.filter { !(($0["command"] as? String) ?? "").contains(marker) }
                if others.isEmpty { return nil }
                var copy = group
                copy["hooks"] = others
                return copy
            }
            hooks[event] = kept.isEmpty ? nil : kept
        }
        settings["hooks"] = hooks.isEmpty ? nil : hooks
        return settings
    }

    public static func isInstalled(in settings: [String: Any]) -> Bool {
        guard let hooks = settings["hooks"] as? [String: Any] else { return false }
        return events.allSatisfy { event in
            (hooks[event] as? [[String: Any]] ?? []).contains { group in
                (group["hooks"] as? [[String: Any]] ?? []).contains { (($0["command"] as? String) ?? "").contains(marker) }
            }
        }
    }
}

/// `notify` do Codex em `~/.codex/config.toml`.
public enum CodexNotify {
    public enum Outcome: Equatable {
        case installed(String)
        case alreadyInstalled
        /// Já existe um `notify` de outro programa: não mexe, para não quebrar o que a pessoa usa.
        case conflict(existing: String)
    }

    public static func line(script: String) -> String {
        let escaped = script.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        return "notify = [\"\(escaped)\", \"codex\"]"
    }

    /// `notify` é chave do topo do TOML: entra antes da primeira tabela (`[...]`).
    public static func install(into toml: String, script: String) -> Outcome {
        var lines = toml.components(separatedBy: "\n")
        let firstTable = lines.firstIndex { $0.trimmingCharacters(in: .whitespaces).hasPrefix("[") } ?? lines.count
        if let existing = lines[..<firstTable].first(where: { isNotify($0) }) {
            return existing.contains(ClaudeHooks.marker) ? .alreadyInstalled : .conflict(existing: existing.trimmingCharacters(in: .whitespaces))
        }
        let block = ["# DeskWeb: avisa a mesa quando o Codex termina a vez", line(script: script)]
        if toml.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .installed(block.joined(separator: "\n") + "\n")
        }
        var insertAt = firstTable
        while insertAt > 0 && lines[insertAt - 1].trimmingCharacters(in: .whitespaces).isEmpty { insertAt -= 1 }
        lines.insert(contentsOf: firstTable < lines.count ? block + [""] : [""] + block, at: insertAt)
        var result = lines.joined(separator: "\n")
        if !result.hasSuffix("\n") { result += "\n" }
        return .installed(result)
    }

    public static func isInstalled(in toml: String) -> Bool {
        toml.components(separatedBy: "\n").contains { isNotify($0) && $0.contains(ClaudeHooks.marker) }
    }

    private static func isNotify(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("notify") else { return false }
        return trimmed.dropFirst("notify".count).trimmingCharacters(in: .whitespaces).hasPrefix("=")
    }
}

/// O script que os hooks chamam. Lê porta e token do arquivo `connection` (ao lado dele) e nunca falha:
/// o agente não pode travar nem dar erro por causa da mesa.
public enum AgentHookScript {
    public static let source = #"""
    #!/bin/bash
    # Gerado pelo DeskWeb (Ajustes › Agentes). Manda o evento do agente (Claude Code ou Codex) para a mesa.
    # Sai sempre com 0 e sem escrever nada: o agente não pode travar nem receber texto por causa do DeskWeb.
    if [ "${1:-}" = "codex" ]; then source="codex"; payload="${2:-}"; else source="claude"; payload="$(cat)"; fi
    dir="$(cd "$(dirname "$0")" && pwd)"
    port=""; token=""
    if [ -r "$dir/connection" ]; then
      while IFS='=' read -r key value; do
        case "$key" in
          DESKWEB_PORT) port="$value" ;;
          DESKWEB_TOKEN) token="$value" ;;
        esac
      done < "$dir/connection"
    fi
    [ -n "$port" ] && [ -n "$token" ] && [ -n "$payload" ] || exit 0
    printf '%s' "$payload" | /usr/bin/curl -s -o /dev/null --connect-timeout 1 -m 3 \
      -H @<(printf 'Authorization: Bearer %s\n' "$token") -H "Content-Type: application/json" \
      --data-binary @- "http://127.0.0.1:$port/v1/agents/events?source=$source" >/dev/null 2>&1
    exit 0
    """#

    /// Conteúdo do arquivo `connection` (permissão 600).
    public static func connection(port: Int, token: String) -> String {
        "DESKWEB_PORT=\(port)\nDESKWEB_TOKEN=\(token)\n"
    }
}
