// Gerado pelo DeskWeb (Ajustes › Agentes): conta à mesa o que cada sessão do OpenCode está fazendo. Marca: deskweb-hook.
import { readFileSync } from "node:fs"
import { basename } from "node:path"

const CONNECTION = "__CONNECTION__"

async function send(session, cwd, state, detail) {
  try {
    // Lido a cada aviso: a porta e o token podem mudar com o OpenCode aberto.
    const text = readFileSync(CONNECTION, "utf8")
    const port = /port"?\s*[=:]\s*"?(\d+)/i.exec(text)?.[1]
    const token = /token"?\s*[=:]\s*"?([^"\s]+)/i.exec(text)?.[1]
    if (!port || !token) return
    await fetch(`http://127.0.0.1:${port}/v1/agents/events`, {
      method: "POST",
      headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json", "X-DeskWeb-App": process.env.__CFBundleIdentifier ?? "" },
      body: JSON.stringify({ source: "opencode", session, cwd, state, detail }),
      signal: AbortSignal.timeout(3000),
    })
  } catch {
    // Sem a mesa ouvindo não há o que fazer: o OpenCode segue.
  }
}

function describe(tool, input) {
  if (!tool) return undefined
  const what = input?.command ?? (input?.filePath ? basename(input.filePath) : input?.pattern ?? input?.url)
  return typeof what === "string" ? `${tool}: ${what}` : tool
}

/** O que cada evento quer dizer na mesa; nada para os que não mudam o que aparece. */
function translate(type, data, tools) {
  switch (type) {
    case "session.created": return ["idle"]
    case "session.execution.started": return ["working"]
    case "session.tool.called": return ["working", describe(tools.get(data.id) ?? "", data.input)]
    case "permission.asked": return ["waiting", [data.action, data.resources?.[0]].filter(Boolean).join(": ")]
    case "form.created": return ["waiting", data.form?.title]
    case "permission.replied": case "form.replied": case "form.cancelled": return ["working"]
    case "session.execution.succeeded": case "session.execution.interrupted": return ["done"]
    case "session.execution.failed": return ["error", data.error?.message]
    case "session.deleted": return ["end"]
  }
}

export default {
  id: "deskweb.agents",
  setup(ctx) {
    const stop = new AbortController()
    const sessions = new Map()
    /** O nome da ferramenta só vem no começo da chamada; o que ela vai fazer, depois. */
    const tools = new Map()
    /** A sessão da pessoa e a pasta: os subagentes contam na de quem os chamou. */
    async function owner(id) {
      if (!sessions.has(id)) {
        const info = await ctx.session.get({ sessionID: id })
        sessions.set(id, { parent: info.parentID, cwd: info.location?.directory })
      }
      const { parent, cwd } = sessions.get(id)
      return parent ? { ...(await owner(parent)), child: true } : { id, cwd }
    }
    void (async () => {
      let queue = Promise.resolve()
      for await (const { type, data } of ctx.event.subscribe({ signal: stop.signal })) {
        if (type === "session.tool.input.started") tools.set(data.id, data.name)
        const change = translate(type, data ?? {}, tools)
        if (type === "session.tool.called") tools.delete(data.id)
        const id = data?.sessionID ?? data?.form?.sessionID
        if (!change || !id) continue
        if (type === "session.created") sessions.set(id, { parent: data.parentID, cwd: data.location?.directory })
        // Um de cada vez, para chegarem na ordem.
        queue = queue.then(async () => {
          const { id: session, cwd, child } = await owner(id)
          // Há um destes por pasta aberta, e todos recebem os eventos de todas. O começo e o fim de um subagente não contam.
          if (cwd !== ctx.location.directory || (child && !["waiting", "working"].includes(change[0]))) return
          await send(session, cwd, ...change)
        }).catch(() => {})
      }
    })().catch(() => {})
    return () => stop.abort()
  },
}
