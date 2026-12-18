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

/// Hooks do Cursor em `~/.cursor/hooks.json` (`{"version": 1, "hooks": {"evento": [{"command": ...}]}}`).
/// Valem para o editor e para o `cursor-agent`.
public enum CursorHooks {
    public static let events = ["sessionStart", "beforeSubmitPrompt", "preToolUse", "postToolUse", "stop", "sessionEnd"]

    public static func command(script: String, event: String) -> String {
        "\"\(script)\" cursor \(event)"
    }

    /// Acrescenta um hook por evento, trocando os do DeskWeb que já existiam; o resto fica como estava.
    public static func install(into config: [String: Any], script: String) -> [String: Any] {
        var config = remove(from: config)
        var hooks = config["hooks"] as? [String: Any] ?? [:]
        for event in events {
            var list = hooks[event] as? [[String: Any]] ?? []
            list.append(["command": command(script: script, event: event), "timeout": 5])
            hooks[event] = list
        }
        config["hooks"] = hooks
        if config["version"] == nil { config["version"] = 1 }
        return config
    }

    /// Tira só os hooks do DeskWeb; eventos que ficarem vazios saem também.
    public static func remove(from config: [String: Any]) -> [String: Any] {
        var config = config
        guard var hooks = config["hooks"] as? [String: Any] else { return config }
        for (event, value) in hooks {
            guard let list = value as? [[String: Any]] else { continue }
            let kept = list.filter { !isDeskWeb($0) }
            hooks[event] = kept.isEmpty ? nil : kept
        }
        config["hooks"] = hooks
        return config
    }

    public static func isInstalled(in config: [String: Any]) -> Bool {
        guard let hooks = config["hooks"] as? [String: Any] else { return false }
        return events.allSatisfy { event in (hooks[event] as? [[String: Any]] ?? []).contains(where: isDeskWeb) }
    }

    private static func isDeskWeb(_ hook: [String: Any]) -> Bool {
        ((hook["command"] as? String) ?? "").contains(ClaudeHooks.marker)
    }
}

/// Hooks do Antigravity (`agy`) em `~/.gemini/config/hooks.json`. O arquivo agrupa os hooks por dono
/// (`{"orca-status": {...}, "deskweb": {...}}`): o DeskWeb mexe só no grupo `deskweb`.
public enum AntigravityHooks {
    public static let group = "deskweb"
    public static let events = ["PreInvocation", "PreToolUse", "PostToolUse", "PostInvocation", "Stop"]
    /// Eventos de ferramenta usam `matcher` e uma lista `hooks`, como no Claude Code.
    static let toolEvents: Set<String> = ["PreToolUse", "PostToolUse"]

    public static func command(script: String, event: String) -> String {
        "\"\(script)\" agy \(event)"
    }

    public static func install(into config: [String: Any], script: String) -> [String: Any] {
        var config = config
        var hooks: [String: Any] = [:]
        for event in events {
            let hook: [String: Any] = ["type": "command", "command": command(script: script, event: event), "timeout": 10]
            hooks[event] = toolEvents.contains(event) ? [["matcher": "*", "hooks": [hook]]] : [hook]
        }
        config[group] = hooks
        return config
    }

    public static func remove(from config: [String: Any]) -> [String: Any] {
        var config = config
        config[group] = nil
        return config
    }

    public static func isInstalled(in config: [String: Any]) -> Bool {
        guard let hooks = config[group] as? [String: Any] else { return false }
        return events.allSatisfy { hooks[$0] != nil }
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
    # Gerado pelo DeskWeb (Ajustes › Agentes). Manda o evento do agente (Claude Code, Codex, Cursor ou Antigravity)
    # para a mesa. Sai sempre com 0: o agente não pode travar nem dar erro por causa do DeskWeb. Claude Code e Codex
    # não recebem nada na saída; Cursor e Antigravity leem a saída e recebem só a resposta neutra que deixa seguir.
    source="claude"; event=""; payload=""
    case "${1:-}" in
      codex) source="codex"; payload="${2:-}" ;;
      cursor|agy) source="$1"; event="${2:-}" ;;
    esac
    case "$event" in *[!A-Za-z]*) event="" ;; esac
    case "$source:$event" in
      cursor:beforeSubmitPrompt) printf '{"continue":true}\n' ;;
      cursor:*) printf '{}\n' ;;
      agy:Stop) printf '{"decision":""}\n' ;;
      agy:PreToolUse) ;;
      agy:*) printf '{}\n' ;;
    esac

    # O Antigravity pode deixar a entrada aberta depois do JSON: lê até ela fechar, até o JSON parar de crescer
    # terminando em "}", ou por no máximo 3 s.
    read_with_timeout() {
      local tmp reader size last=-1 n=0
      tmp="$(/usr/bin/mktemp -t deskweb-hook 2>/dev/null)" || return 0
      exec 3<&0
      cat <&3 > "$tmp" 2>/dev/null &
      reader=$!
      while [ "$n" -lt 30 ]; do
        kill -0 "$reader" 2>/dev/null || break
        size="$(/usr/bin/wc -c < "$tmp" | /usr/bin/tr -d ' ')"
        if [ "$size" -gt 0 ] && [ "$size" = "$last" ] && [ "$(/usr/bin/tr -d '[:space:]' < "$tmp" | /usr/bin/tail -c 1)" = "}" ]; then
          break
        fi
        last="$size"; n=$((n + 1)); /bin/sleep 0.1
      done
      kill "$reader" 2>/dev/null; wait "$reader" 2>/dev/null
      payload="$(cat "$tmp")"; rm -f "$tmp"
    }
    case "$source" in
      codex) ;;
      agy) read_with_timeout ;;
      *) payload="$(cat)" ;;
    esac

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
    query="source=$source"
    [ -n "$event" ] && query="$query&event=$event"
    cwd="${PWD//[$'\r\n']/}"
    # O app em que o agente roda (iTerm, Terminal, VS Code...): um clique na sessão, na mesa, traz ele para a frente.
    app="${__CFBundleIdentifier//[^A-Za-z0-9._-]/}"
    printf '%s' "$payload" | /usr/bin/curl -s -o /dev/null --connect-timeout 1 -m 3 \
      -H @<(printf 'Authorization: Bearer %s\nX-DeskWeb-Cwd: %s\nX-DeskWeb-App: %s\n' "$token" "$cwd" "$app") -H "Content-Type: application/json" \
      --data-binary @- "http://127.0.0.1:$port/v1/agents/events?$query" >/dev/null 2>&1
    exit 0
    """#

    /// Conteúdo do arquivo `connection` (permissão 600).
    public static func connection(port: Int, token: String) -> String {
        "DESKWEB_PORT=\(port)\nDESKWEB_TOKEN=\(token)\n"
    }
}
