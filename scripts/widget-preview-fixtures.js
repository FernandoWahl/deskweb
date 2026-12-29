// Dados de exemplo para as prévias da Galeria de widgets (scripts/make-widget-previews.mjs).
// Roda na página, depois de window.deskweb: fixa o relógio em 10:42, põe cidade e clima, completa agenda, lembretes, agentes e caixa de entrada e responde
// deskweb.fetch como se fossem as contas de GitHub, GitLab, Kanbanize, openGym e openNutrition. Tudo inventado (projetos da "acme").
;(() => {
  // Relógio fixo às 10:42 de hoje: todas as prévias mostram a mesma hora, de dia e dentro do horário de trabalho.
  const RealDate = Date
  const hoje0 = new RealDate()
  const deslocamento = new RealDate(hoje0.getFullYear(), hoje0.getMonth(), hoje0.getDate(), 10, 42).getTime() - RealDate.now()
  class PreviewDate extends RealDate {
    constructor(...args) {
      if (args.length) super(...args)
      else super(RealDate.now() + deslocamento)
    }
    static now() {
      return RealDate.now() + deslocamento
    }
  }
  window.Date = PreviewDate

  // Registros dos widgets do dia a dia (água, café, contador, hábitos, pausas e remédios): hoje e os seis dias anteriores.
  const diaDe = (n) => { const d = new Date(); d.setDate(d.getDate() - n); return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}` }
  const horaDe = (h, m) => new Date().setHours(h, m, 0, 0)
  const registros = (nome, hoje, antes) => localStorage.setItem(`deskweb.registros.${nome}`, JSON.stringify(Object.fromEntries([hoje, ...antes].map((v, n) => [diaDe(n), v]).filter(([, v]) => v))))
  const totais = (...valores) => valores.map((v) => v && [[0, v]])
  registros('agua', [[horaDe(7, 40), 500], [horaDe(9, 5), 200], [horaDe(10, 10), 500]], totais(1700, 0, 2200, 1500, 2000, 1800))
  registros('cafe', [[horaDe(7, 50), 1], [horaDe(9, 30), 1]], totais(3, 2, 4, 3, 4, 2))
  registros('contador.frutas', [[horaDe(7, 45), 1], [horaDe(10, 0), 1]], totais(3, 1, 2, 3, 0, 2))
  registros('pausas', [horaDe(9, 20), horaDe(9, 54)], [])
  registros('remedios', { 'Vitamina D#1': horaDe(8, 12) }, [])
  registros('habitos', ['Treinar', 'Estudar inglês'], [['Treinar', 'Ler 20 minutos'], ['Treinar', 'Ler 20 minutos', 'Meditar'], ['Ler 20 minutos', 'Estudar inglês'], ['Ler 20 minutos', 'Meditar', 'Estudar inglês'], ['Treinar', 'Ler 20 minutos', 'Estudar inglês'], ['Ler 20 minutos', 'Meditar']])

  const now = Date.now()
  const min = 60 * 1000
  const hora = 60 * min
  const dia = 24 * hora
  const iso = (ms) => new Date(ms).toISOString()
  const hoje = new Date()
  const as = (dias, h, m = 0) => new Date(hoje.getFullYear(), hoje.getMonth(), hoje.getDate() + dias, h, m).getTime()
  const d = window.deskweb

  d.settings = { ...d.settings, city: 'São Paulo', latitude: -23.55, longitude: -46.63 }
  d.weather = { temperature: 24, apparent: 25, code: 2, windSpeed: 11, windGusts: 19, isDay: true, rainRecently: false, updatedAt: iso(now - 10 * min) }

  // Tocando agora: faixa inventada, com uma capa desenhada aqui (degradê com um círculo), parada aos 1:24 de 3:52.
  const capa = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 320 320"><defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#ff7a59"/><stop offset="0.55" stop-color="#c0397a"/><stop offset="1" stop-color="#3b2a7a"/></linearGradient></defs><rect width="320" height="320" fill="url(#g)"/><circle cx="200" cy="130" r="70" fill="#ffd27a" opacity="0.85"/><path d="M0 250 Q80 200 160 240 T320 220 V320 H0Z" fill="#1d1640" opacity="0.8"/></svg>`
  d.nowPlaying = {
    app: { name: 'Música', bundleId: 'com.apple.Music' }, title: 'Luz de Fim de Tarde', artist: 'Os Exemplares', album: 'Horizonte', kind: 'music',
    playing: true, rate: 1, duration: 232, elapsed: 84, elapsedAt: now,
    artwork: `data:image/svg+xml;charset=utf-8,${encodeURIComponent(capa)}`, artworkWidth: 320, artworkHeight: 320,
  }

  // Perfis: Trabalho pela regra de horário, com uma reunião às 14:00.
  const trecho = (h, profile, kind, from) => ({ at: horaDe(h, 0), profile, kind, ...(from && { from }) })
  const comTodos = ['perfil', 'por-que-trocou', 'proxima-troca']
  d.profiles = {
    list: [['trabalho', 'Trabalho', 'briefcase', 'blue'], ['pessoal', 'Pessoal', 'house', 'green'], ['foco', 'Foco', 'moon', 'purple'],
      ['viagem', 'Viagem', 'airplane', 'orange']].map(([id, name, symbol, color]) => ({ id, name, symbol, color, widgets: comTodos })),
    current: 'trabalho', active: 'trabalho', desks: true, automatic: true, chosen: false,
    reason: { kind: 'rule', until: horaDe(18, 0), start: 480, end: 1080, weekdays: [2, 3, 4, 5, 6] },
    history: [trecho(8, 'trabalho', 'rule', 'pessoal')],
    next: [trecho(14, 'foco', 'meeting'), trecho(15, 'trabalho', 'rule'), trecho(18, 'pessoal', 'fallback')],
    day: [trecho(0, 'pessoal', 'fallback'), trecho(8, 'trabalho', 'rule'), trecho(14, 'foco', 'meeting'), trecho(15, 'trabalho', 'rule'), trecho(18, 'pessoal', 'fallback')],
  }

  // Previsão de 7 dias (Open-Meteo) sem rede.
  const fetchReal = window.fetch.bind(window)
  window.fetch = (url, init) => {
    if (!String(url).includes('api.open-meteo.com')) return fetchReal(url, init)
    const json = (dados) => Promise.resolve(new Response(JSON.stringify(dados), { headers: { 'content-type': 'application/json' } }))
    if (String(url).includes('air-quality')) return json({ current: { us_aqi: 42 } })
    if (String(url).includes('minutely_15')) return json({ current: { uv_index: 6 }, minutely_15: { precipitation: [0, 0, 0.3, 0.9, 0.6] } })
    const dias = Array.from({ length: 7 }, (_, i) => {
      const data = new Date(hoje.getFullYear(), hoje.getMonth(), hoje.getDate() + i)
      return `${data.getFullYear()}-${String(data.getMonth() + 1).padStart(2, '0')}-${String(data.getDate()).padStart(2, '0')}`
    })
    const daily = {
      time: dias,
      weather_code: [2, 61, 80, 3, 0, 1, 95],
      temperature_2m_max: [27, 22, 23, 25, 29, 30, 26],
      temperature_2m_min: [18, 16, 15, 16, 18, 19, 19],
      precipitation_probability_max: [10, 80, 60, 20, 0, 5, 70],
    }
    return json({ daily })
  }

  d.calendar = {
    access: 'granted',
    events: [
      { id: 'e1', title: 'Daily do time', start: as(0, 9, 30), end: as(0, 9, 45), allDay: false, busy: true, calendar: 'Trabalho', color: '#4f8df7', location: 'Sala Lua' },
      { id: 'e2', title: 'Revisão do design', start: as(0, 14), end: as(0, 15), allDay: false, busy: true, calendar: 'Trabalho', color: '#4f8df7', location: '' },
      { id: 'e3', title: 'Academia', start: as(0, 19), end: as(0, 20), allDay: false, busy: true, calendar: 'Pessoal', color: '#3fbf7f', location: '' },
      { id: 'e4', title: 'Aniversário da Ana', start: as(1, 0), end: as(2, 0), allDay: true, busy: false, calendar: 'Pessoal', color: '#e8a33c', location: '' },
      { id: 'e5', title: 'Planejamento da sprint', start: as(1, 10), end: as(1, 11, 30), allDay: false, busy: true, calendar: 'Trabalho', color: '#4f8df7', location: 'Sala Sol' },
    ],
  }
  d.reminders = {
    access: 'granted',
    items: [
      { id: 'r1', title: 'Pagar a conta de luz', due: as(0, 18), dueTime: true, priority: 1, list: 'Casa', color: '#e85d5d' },
      { id: 'r2', title: 'Responder o orçamento', due: as(0, 0), dueTime: false, priority: 5, list: 'Trabalho', color: '#4f8df7' },
      { id: 'r3', title: 'Comprar café', due: as(1, 0), dueTime: false, priority: 0, list: 'Compras', color: '#e8a33c' },
      { id: 'r4', title: 'Marcar dentista', due: null, dueTime: false, priority: 9, list: 'Pessoal', color: '#3fbf7f' },
    ],
  }
  d.agents = [
    { id: 'claude:1', source: 'claude', project: 'loja', state: 'waiting', detail: 'Posso rodar os testes?', since: now - 2 * min, updated: now - 2 * min },
    { id: 'codex:2', source: 'codex', project: 'api', state: 'working', detail: 'Editando src/pedidos.ts', since: now - 6 * min, updated: now - 20 * 1000, pinned: true, subagents: 2, tasks: { done: 3, total: 7 } },
    { id: 'claude:3', source: 'claude', project: 'site', state: 'done', detail: 'Pronto: página de preços', since: now - 25 * min, updated: now - 25 * min },
    { id: 'gemini:5', source: 'gemini', project: 'loja', state: 'working', detail: 'Revisando o carrinho', since: now - 4 * min, updated: now - 1 * min },
    { id: 'cursor:4', source: 'cursor', project: 'app-mobile', state: 'idle', detail: '', since: now - 2 * hora, updated: now - 2 * hora },
  ]
  d.inbox = [
    { id: 'i1', title: 'Deploy da loja concluído', text: 'Versão 2.4.0 em produção.', level: 'ok', source: 'CI', icon: 'checkmark.circle', created: now - 5 * min, updated: now - 5 * min },
    { id: 'i2', title: 'Fila de e-mails atrasada', text: '312 mensagens esperando há 10 min.', level: 'warning', source: 'Monitor', icon: 'exclamationmark.triangle', created: now - 18 * min, updated: now - 12 * min },
    { id: 'i3', title: 'Backup noturno', text: 'Terminou em 14 min.', level: 'info', source: 'n8n', icon: 'externaldrive', created: now - 7 * hora, updated: now - 7 * hora },
  ]

  // ——— GitLab (GraphQL): uma resposta com tudo o que os quatro widgets pedem ———
  const etapas = (...estados) => ({ nodes: ['build', 'test', 'deploy'].map((name, i) => ({ name, status: estados[i] || 'created' })) })
  const pipeline = (status, ref, inicio, duracao, user, stages) => ({
    status, ref, createdAt: iso(now - inicio), finishedAt: status === 'RUNNING' ? null : iso(now - inicio + duracao * 1000),
    duration: duracao, user: { username: user }, stages,
  })
  const projetos = [
    { name: 'loja', fullPath: 'acme/loja', pipelines: { nodes: [pipeline('RUNNING', 'main', 4 * min, 0, 'voce', etapas('success', 'running')), pipeline('SUCCESS', 'main', 3 * hora, 412, 'voce', etapas('success', 'success', 'success'))] } },
    { name: 'api', fullPath: 'acme/api', pipelines: { nodes: [pipeline('FAILED', 'feature/frete', 40 * min, 288, 'voce', etapas('success', 'failed', 'skipped'))] } },
    { name: 'site', fullPath: 'acme/site', pipelines: { nodes: [pipeline('SUCCESS', 'main', 2 * hora, 196, 'ana', etapas('success', 'success', 'success'))] } },
    { name: 'pagamentos', fullPath: 'acme/pagamentos', pipelines: { nodes: [pipeline('SUCCESS', 'main', 5 * hora, 534, 'bruno', etapas('success', 'success', 'success'))] } },
  ]
  const mr = (iid, title, projeto, horas, extra = {}) => ({
    iid: String(iid), title, draft: false, webUrl: `https://gitlab.example/acme/${projeto}/-/merge_requests/${iid}`,
    updatedAt: iso(now - horas * hora), approved: false, approvalsRequired: 2, approvalsLeft: 1, detailedMergeStatus: 'NOT_APPROVED',
    project: { name: projeto, fullPath: `acme/${projeto}` }, headPipeline: { status: 'SUCCESS' }, ...extra,
  })
  const revisao = [mr(482, 'Cálculo de frete por região', 'api', 0.5, { headPipeline: { status: 'RUNNING' } }), mr(77, 'Novo cabeçalho da home', 'site', 3)]
  const meusMrs = [
    mr(479, 'Cupom no carrinho', 'loja', 1, { approvalsLeft: 0, approved: true, detailedMergeStatus: 'MERGEABLE' }),
    mr(31, 'Retentativa de cobrança', 'pagamentos', 20, { draft: true, headPipeline: { status: 'FAILED' } }),
  ]
  const gitlab = {
    data: {
      currentUser: {
        username: 'voce',
        revisao: { count: revisao.length, nodes: revisao },
        atribuidos: { count: 0, nodes: [] },
        meus: { count: meusMrs.length, nodes: meusMrs },
      },
      recentes: { nodes: projetos },
      porCaminho: { nodes: [] },
    },
  }

  // ——— GitHub: PRs (GraphQL) e Actions (REST) ———
  const pr = (number, title, repo, horas, extra = {}) => ({
    number, title, isDraft: false, url: `https://github.com/acme/${repo}/pull/${number}`, updatedAt: iso(now - horas * hora),
    reviewDecision: 'REVIEW_REQUIRED', mergeable: 'MERGEABLE', repository: { name: repo, nameWithOwner: `acme/${repo}` },
    commits: { nodes: [{ commit: { statusCheckRollup: { state: 'SUCCESS' } } }] }, ...extra,
  })
  const github = {
    data: {
      viewer: { login: 'voce' },
      revisao: { nodes: [pr(1204, 'Busca com filtros salvos', 'web', 0.7, { commits: { nodes: [{ commit: { statusCheckRollup: { state: 'PENDING' } } }] } }), pr(88, 'Atualiza dependências', 'cli', 5)] },
      atribuidos: { nodes: [] },
      meus: { nodes: [pr(1199, 'Modo escuro no painel', 'web', 2, { reviewDecision: 'APPROVED' }), pr(342, 'Exporta relatório em CSV', 'api', 26, { mergeable: 'CONFLICTING', commits: { nodes: [{ commit: { statusCheckRollup: { state: 'FAILURE' } } }] } })] },
    },
  }
  const run = (repo, status, conclusion, name, title, branch, actor, minutos) => ({
    name, display_title: title, status, conclusion, head_branch: branch, actor: { login: actor },
    created_at: iso(now - minutos * min), updated_at: iso(now - minutos * min),
  })
  const runs = {
    'acme/web': run('web', 'in_progress', null, 'CI', 'Busca com filtros salvos', 'busca-filtros', 'voce', 3),
    'acme/api': run('api', 'completed', 'failure', 'Testes', 'Exporta relatório em CSV', 'relatorio-csv', 'voce', 50),
    'acme/cli': run('cli', 'completed', 'success', 'Release', 'v1.8.0', 'main', 'ana', 120),
    'acme/docs': run('docs', 'completed', 'success', 'Deploy', 'Guia de instalação', 'main', 'bruno', 300),
  }

  // ——— Kanbanize (API v2): estrutura do board e cards ———
  const coluna = (name, section, limit) => ({ name, section, limit, parent_column_id: 0, workflow_id: 1 })
  const estrutura = {
    data: {
      name: 'Produto',
      workflow_order: [1],
      workflows: { 1: { type: 0, is_enabled: 1, top_columns: [10, 20, 30, 31, 32, 40] } },
      columns: { 10: coluna('Backlog', 1, 0), 20: coluna('A fazer', 2, 0), 30: coluna('Desenvolvimento', 3, 4), 31: coluna('Revisão', 3, 2), 32: coluna('Testes', 3, 2), 40: coluna('Pronto', 4, 0) },
      child_columns: {},
    },
  }
  const card = (id, title, column, section, dono, diasParado, extra = {}) => ({
    card_id: id, custom_id: `PRD-${id}`, title, board_id: 7, owner_user_id: dono, column_id: column, section,
    is_blocked: 0, block_reason: null, deadline: null, in_current_position_since: iso(now - diasParado * dia), ...extra,
  })
  const cards = {
    data: [
      card(311, 'Checkout em uma página', 30, 3, 5, 2),
      card(318, 'Alerta de estoque baixo', 30, 3, 5, 7),
      card(322, 'Exportar pedidos em CSV', 31, 3, 5, 1, { is_blocked: 1, block_reason: { comment: 'Esperando acesso ao bucket' } }),
      card(305, 'Cupom de primeira compra', 32, 3, 9, 3, { deadline: iso(now + dia) }),
      card(329, 'Login com Apple', 30, 3, 9, 1),
      card(330, 'Revisar textos da home', 31, 3, 12, 6),
      card(331, 'Busca por voz', 31, 3, 12, 2),
      card(336, 'Página de devoluções', 20, 2, 5, 1),
      card(337, 'Notificação de entrega', 20, 2, 12, 4),
      card(340, 'Programa de pontos', 10, 1, 9, 12),
    ],
  }

  // ---- openGym e openNutrition ----
  const diaIso = (n) => { const x = new Date(); x.setDate(x.getDate() + n); return `${x.getFullYear()}-${String(x.getMonth() + 1).padStart(2, '0')}-${String(x.getDate()).padStart(2, '0')}` }
  const treino = (n, routineId, vol, min) => {
    const start = Date.now() + n * 86400000
    return { d: diaIso(n), start, end: start + min * 60000, routineId, name: { a: 'Peito e tríceps', b: 'Costas e bíceps' }[routineId], vol, prs: n > -7 ? ['1', '2'] : [] }
  }
  // A semana começa três dias antes de hoje: a prévia mostra dias feitos e dias por vir, seja qual for o dia da captura.
  if (d.widgets.items.some((i) => i.widget.includes('treino'))) d.format.firstWeekday = (new Date().getDay() + 4) % 7 + 1
  const diaDaSemana = (n) => (new Date().getDay() + n + 7) % 7
  const pesos = [83, 83.2, 82.7, 82.9, 82.5, 82.6, 82.2, 82.4, 82, 82.1, 81.8, 81.9, 81.5, 81.6, 81.4]
  const openGym = {
    rev: 1, wid: 'demo',
    state: {
      unit: 'kg', targetW: 78, dayPlan: {},
      routines: [{ id: 'a', name: 'Peito e tríceps', ex: [4, 3, 3, 3, 3, 3].map((sets, i) => ({ id: String(i), sets })) }, { id: 'b', name: 'Costas e bíceps', ex: [{ id: '9', sets: 4 }] }],
      week: { [diaDaSemana(0)]: 'a', [diaDaSemana(-1)]: 'b', [diaDaSemana(2)]: 'b', [diaDaSemana(-3)]: 'a' },
      workouts: [treino(-1, 'b', 6320, 62), treino(-3, 'a', 4980, 64), ...[21700, 22100, 20400, 21000, 17900, 19600, 18200].map((vol, i) => treino(-7 * (i + 1), 'a', vol, 58))],
      bodyweight: pesos.map((w, i) => ({ d: diaIso((i - 14) * 2), w })),
    },
  }
  const nutricao = {
    days: [2310, 2620, 2450, 2180, 2390, 2240, 1480].map((energy, i) => ({
      date: diaIso(i - 6), energy, protein: 96, carbohydrate: 168, fat: 47, fibre: 19, complete: true, targets: { energy: 2400, protein: 150, fibre: 30 },
    })),
    bodyWeights: [],
    fasting: { enabled: true, goalHours: 16, startedAt: new Date(Date.now() - (13 * 60 + 20) * 60000).toISOString(), last: null },
  }

  const responder = (body, status = 200) => Promise.resolve(new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } }))
  d.fetch = (conta, caminho) => {
    if (conta === 'demo-gitlab') return responder(gitlab)
    if (conta === 'demo-github') {
      if (caminho === '/graphql') return responder(github)
      if (caminho.startsWith('/user/repos')) return responder(Object.keys(runs).map((full_name) => ({ full_name })))
      const repo = Object.keys(runs).find((nome) => caminho.startsWith(`/repos/${nome}/`))
      return responder({ workflow_runs: repo ? [runs[repo]] : [] })
    }
    if (conta === 'demo-opengym') return responder(openGym)
    if (conta === 'demo-opennutrition') return responder(nutricao)
    if (conta === 'demo-kanbanize') {
      if (caminho.startsWith('/api/v2/me')) return responder({ data: { user_id: 5 } })
      if (caminho.includes('/currentStructure')) return responder(estrutura)
      if (caminho.startsWith('/api/v2/cards')) {
        const dono = new URLSearchParams(caminho.split('?')[1] || '').get('owner_user_ids')
        return responder(dono ? { data: cards.data.filter((c) => String(c.owner_user_id) === dono) } : cards)
      }
    }
    return responder({ message: 'not found' }, 404)
  }
})()
