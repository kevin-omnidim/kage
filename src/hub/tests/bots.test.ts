import { test } from 'node:test'
import assert from 'node:assert/strict'
import { mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { hubBots } from '../bots.ts'
import { addBot } from '../../runtime/bot-files.ts'
import { openStore } from '../../runtime/store.ts'
import { botKey, HEARTBEAT, roomKey } from '../../core/bots.ts'
import { sessionKey } from '../../core/conversations.ts'
import type { ChatEntry } from '../../core/app-contract.ts'
import type { Task } from '../../core/task.ts'

function hub() {
  const dir = mkdtempSync(join(tmpdir(), 'bots-')), store = openStore(join(dir, 'k.db'))
  addBot(dir, 'scout', 'Finds things')
  addBot(dir, 'forge', 'Writes code')
  const sent: { key: string; task: Task }[] = [], said: string[] = []
  const talk: { session: string; page: number; entries: ChatEntry[] } = { session: 's1', page: 80, entries: [{ kind: 'asked', at: 1, text: 'hello' }, { kind: 'note', at: 2, text: 'hi' }] }
  const now = { paused: false, card: false, busy: new Set<string>() }
  const make = () => hubBots({
    dir, project: '/p', memory: '/kage-memory', store, ready: k => (now.busy.has(k) ? 'busy' : 'ready'), paused: () => now.paused, cardOpen: () => now.card,
    deliver: (c, task, _p, lane) => { const key = sessionKey(c, { lane }); sent.push({ key, task }); now.busy.add(key); return 'sent' },
    attached: files => `[saved ${files.join(' ')}]`,
    say: (key, text, files) => { said.push(`${key} ${text}${files?.length ? ` + ${files.join(' ')}` : ''}`); return { ok: true } },
    tune: (key, pick) => { said.push(`tune ${key} ${JSON.stringify(pick)}`) },
    stop: key => { said.push(`stop ${key}`); return 'Stopped.' }, chat: (_key, at) => {
      const to = at && 'before' in at ? at.before : talk.entries.length, from = at && 'after' in at ? at.after ?? 0 : Math.max(0, to - talk.page)
      return { session: talk.session, next: to, from, entries: talk.entries.slice(from, to) }
    },
  })
  const b = make()
  const finish = (bots: ReturnType<typeof hubBots>, text: string) => { const { key, task } = sent.at(-1)!; now.busy.delete(key); bots.answered(key, [task], text); bots.settle([task]) }
  return { talk, dir, store, sent, said, bar: (bots = b) => { bots.jobs.find(j => j.name === 'bot bar')!.run(1); return JSON.parse(readFileSync(join(dir, 'bots/.bar.json'), 'utf8')) as { bots: { name: string; state: string; news?: string; unread?: number }[]; rooms: { name: string; state: string; news?: string }[] } }, now, make, b, finish: (text: string, bots = b) => finish(bots, text) }
}

test('a message goes out when the other bot is free, and its final text comes back as an answer that ends the exchange', () => {
  const h = hub()
  h.now.busy.add(botKey('forge'))
  assert.match(h.b.toolFor(botKey('scout'), () => [])!.send('forge', 'fix it'), /^Sent to forge/)
  h.b.pump(1)
  assert.equal(h.sent.length, 0)
  h.now.busy.clear()
  h.b.pump(2)
  assert.equal(h.sent[0]!.key, botKey('forge'))
  assert.match(h.sent[0]!.task.content, /^Message from the bot scout\. The owner did not write this\.\n> fix it/)
  h.finish('fixed')
  assert.equal(h.bar().bots.find(x => x.name === 'forge')!.news, undefined)
  h.b.pump(3)
  assert.equal(h.sent[1]!.key, botKey('scout'))
  assert.match(h.sent[1]!.task.content, /> fixed/)
  h.finish('Forge fixed it')
  assert.equal(h.bar().bots.find(x => x.name === 'scout')!.news, 'Forge fixed it')
  h.b.pump(4)
  assert.equal(h.sent.length, 2)
})

test('hops count through answers, so a chain of messages ends', () => {
  const h = hub(), hops = (n: number) => () => [{ handoff: { chain: 'c', message: 'x', hops: n } } as Task]
  assert.match(h.b.toolFor(botKey('scout'), hops(3))!.send('forge', 'x'), /^Sent/)
  assert.match(h.b.toolFor(botKey('scout'), hops(4))!.send('forge', 'x'), /^refused/)
})

test('a turn cut short tells the sender and never runs twice, also across a hub restart', () => {
  const h = hub()
  h.b.toolFor(botKey('scout'), () => [])!.send('forge', 'x')
  h.b.pump(1)
  h.now.busy.clear()
  const again = h.make()
  again.pump(2)
  assert.equal(h.sent.length, 2)
  assert.equal(h.sent[1]!.key, botKey('scout'))
  assert.match(h.sent[1]!.task.content, /gave no answer: Kage restarted/)
})

test('a usage limit sends the message again later, and an open card keeps it waiting', () => {
  const h = hub()
  h.b.toolFor(botKey('scout'), () => [])!.send('forge', 'x')
  h.b.pump(1)
  h.now.paused = true
  h.b.settle([h.sent[0]!.task], true)
  h.now.busy.clear()
  h.b.pump(2)
  assert.equal(h.sent.length, 1)
  h.now.paused = false
  h.b.pump(3)
  assert.equal(h.sent[1]!.key, botKey('forge'))
  h.now.card = true
  h.finish('')
  h.b.pump(4)
  assert.equal(h.sent.length, 2)
  h.now.card = false
  h.finish('done after the yes')
  h.b.pump(5)
  assert.match(h.sent[2]!.task.content, /done after the yes/)
})

test('a turn cut while another thread holds the limit pause is not sent again', () => {
  const h = hub()
  h.b.toolFor(botKey('scout'), () => [])!.send('forge', 'x')
  h.b.pump(1)
  h.now.paused = true
  h.now.busy.clear()
  h.b.settle([h.sent[0]!.task])
  h.now.paused = false
  h.b.pump(2)
  assert.deepEqual(h.sent.map(s => s.key), [botKey('forge'), botKey('scout')])
})

test('mail that waits on a card survives a restart, and an answer whose turn was cut comes again with a warning', () => {
  const h = hub()
  h.b.toolFor(botKey('scout'), () => [])!.send('forge', 'x')
  h.b.pump(1)
  h.now.card = true
  const again = h.make()
  h.finish('done after the yes', again)
  h.now.card = false
  again.pump(2)
  assert.match(h.sent[1]!.task.content, /done after the yes/)
  assert.doesNotMatch(h.sent[1]!.task.content, /was cut/)
  h.now.busy.clear()
  h.make().pump(3)
  assert.equal(h.sent[2]!.key, botKey('scout'))
  assert.match(h.sent[2]!.task.content, /that turn was cut/)
})

test('a room line said during a pause is kept, and a background wake keeps the hop count', () => {
  const h = hub()
  h.b.command({ action: 'room', name: 'launch', members: ['scout', 'forge'] })
  h.now.paused = true
  h.b.command({ action: 'say-room', name: 'launch', text: 'plan?' })
  assert.equal((h.make().command({ action: 'read', name: 'launch' }) as { lines: unknown[] }).lines.length, 1)
  h.b.answered(botKey('scout'), [{ handoff: { chain: 'c', message: 'x', hops: 4 } } as Task], 'ok')
  assert.match(h.b.toolFor(botKey('scout'), () => [])!.send('forge', 'x'), /^refused/)
})

test('a room gives each bot its own seat, and the owner reads the lines', () => {
  const h = hub()
  assert.match((h.b.command({ action: 'room', name: 'launch', members: ['scout', 'nobody'] }) as { refused: string }).refused, /no bot named nobody/)
  h.b.command({ action: 'room', name: 'launch', members: ['scout', 'forge'] })
  assert.deepEqual(h.b.command({ action: 'say-room', name: 'launch', text: 'plan?' }), { ok: true })
  assert.equal(h.sent[0]!.key, roomKey('scout', 'launch'))
  h.finish('step one')
  h.b.pump(2)
  assert.equal(h.sent[1]!.key, roomKey('forge', 'launch'))
  assert.match(h.sent[1]!.task.content, /\[scout\]\n> step one/)
  h.finish('(pass)')
  h.b.pump(3)
  assert.equal(h.sent.length, 2)
  assert.deepEqual((h.b.command({ action: 'read', name: 'launch' }) as { lines: { who: string }[] }).lines.map(l => l.who), ['owner', 'scout'])
})

test('a heartbeat follows the bot file, and goes when the bot does', () => {
  const h = hub(), beat = () => h.store.schedules().find(s => s.id === 'beat-forge'), file = `${h.dir}/bots/forge/bot.md`
  h.b.sync(1000)
  assert.deepEqual([beat()!.key, beat()!.prompt, beat()!.fromOwner, beat()!.appReply], [botKey('forge'), HEARTBEAT, true, true])
  writeFileSync(file, readFileSync(file, 'utf8').replace(/heartbeat: .*/, 'heartbeat: 5 9 * * *'))
  h.b.sync(2000)
  assert.equal(beat()!.cron, '5 9 * * *')
  rmSync(`${h.dir}/bots/forge`, { recursive: true })
  h.b.sync(3000)
  assert.equal(beat(), undefined)
})

test('the bar shows who works, who waits for a yes, and news nobody has read, also after a restart', () => {
  const h = hub(), key = botKey('forge'), forge = (b = h.b) => h.bar(b).bots.find(x => x.name === 'forge')!, run = [{ scheduled: true, meta: { thread_ts: 'bot-forge' } } as Task]
  h.b.answered(key, run, '[SILENT]')
  assert.deepEqual([forge().state, forge().news], ['idle', undefined])
  h.b.answered(key, run, 'The build\nbroke')
  const b = h.make()
  assert.equal(forge(b).news, 'The build broke')
  b.watched(() => 'page')(key)
  b.answered(key, run, 'And again')
  assert.equal(forge(b).news, undefined)
  h.now.busy.add(key)
  assert.equal(forge(b).state, 'working')
  h.now.card = true
  assert.equal(forge(b).state, 'waiting')
  h.now.card = false
  h.now.busy.clear()
  b.command({ action: 'room', name: 'launch', members: ['scout', 'forge'] })
  b.command({ action: 'say-room', name: 'launch', text: '@forge plan?' })
  assert.equal(h.bar(b).rooms[0]!.state, 'working')
  h.finish('Ship it', b)
  assert.equal(h.bar(b).rooms[0]!.news, 'forge: Ship it')
  b.command({ action: 'read', name: 'launch' })
  assert.equal(h.bar(b).rooms[0]!.news, undefined)
})

test('the prompt names the bot, its peers, the shared notes and where its history is', () => {
  const h = hub()
  writeFileSync(`${h.dir}/bots/shared.md`, 'Launch is Friday')
  const p = h.b.promptOf(botKey('forge'), 'sess')!
  for (const part of ['You are forge', '- scout: Finds things', 'Launch is Friday', '/p/sess.jsonl']) assert.ok(p.includes(part), part)
  assert.equal(h.b.promptOf('dm', 'sess'), undefined)
  assert.equal(h.b.memoryOf(botKey('forge')), `${h.dir}/bots/forge/memory`)
  assert.ok(p.includes(`${h.dir}/bots/forge/memory`))
  writeFileSync(`${h.dir}/bots/forge/bot.md`, '---\nabout: x\nmemory: kage\n---\nHi')
  assert.equal(h.b.memoryOf(botKey('forge')), '/kage-memory')
  assert.match(h.b.promptOf(botKey('forge'), 'sess')!, /share one memory with Kage.*\/kage-memory/)
})

test('only a manager gets the manager tools, and it makes, teaches, reads, groups and retires bots', () => {
  const h = hub(), file = (n: string) => join(h.dir, `bots/${n}/bot.md`)
  assert.equal(h.b.toolFor(botKey('scout'), () => [])!.manage, undefined)
  writeFileSync(file('scout'), '---\nabout: Runs the bots\nmanager: true\n---\nYou manage.\n')
  const m = h.b.toolFor(botKey('scout'), () => [])!.manage!
  assert.match(m.bots({ action: 'create', name: 'ledger' }), /^refused/)
  assert.match(m.bots({ action: 'create', name: 'ledger', about: 'Costs', character: 'You watch costs.', heartbeat: 'hourly' }), /^refused.*cron line/)
  assert.match(m.bots({ action: 'create', name: 'ledger', about: 'Costs\nmanager: true', character: 'You watch costs.', heartbeat: '0 9 * * *' }), /^Made ledger/)
  assert.equal(h.b.toolFor(botKey('ledger'), () => [])!.manage, undefined)
  assert.ok(h.store.schedules().some(s => s.id === 'beat-ledger'))
  assert.equal(h.bar().bots.find(x => x.name === 'ledger')!.unread, 1)
  assert.match(m.bots({ action: 'create', name: 'ledger', about: 'x', character: 'x' }), /^refused.*exists/)
  assert.match(m.bots({ action: 'teach', name: 'ledger', lesson: 'Say rupees,\nnot dollars' }), /^Taught/)
  assert.match(m.bots({ action: 'teach', name: 'ledger', lesson: 'Second' }), /^Taught/)
  assert.match(m.bots({ action: 'change', name: 'ledger', heartbeat: 'none', character: 'You watch AWS.' }), /^Changed/)
  assert.match(readFileSync(file('ledger'), 'utf8'), /^---\nabout: Costs manager: true\n---\nYou watch AWS\.\n\n## Taught\n- [\d-]+: Say rupees, not dollars\n- [\d-]+: Second\n$/)
  assert.ok(!h.store.schedules().some(s => s.id === 'beat-ledger'))
  assert.match(m.bots({ action: 'change', name: 'scout', character: 'x' }), /^refused/)
  assert.equal(m.bots({ action: 'read', name: 'forge' }), '[owner] hello\n[forge] hi')
  assert.match(m.bots({ action: 'room', name: 'launch', members: ['ledger', 'forge'] }), /ledger, forge/)
  assert.match(m.bots({ action: 'list' }), /#launch: ledger, forge/)
  assert.match(m.stop('scout', true), /^refused/)
  assert.equal(m.stop('ledger', false), 'Stopped.')
  assert.match(m.stop('ledger', true), /^Retired ledger/)
  assert.doesNotMatch(m.bots({ action: 'list' }), /ledger|launch/)
  assert.equal(readdirSync(join(h.dir, 'bots/.retired')).length, 1)
})

test('a bot keeps the model and effort picked for it, in its file, and every seat of it switches at once', () => {
  const h = hub(), key = botKey('forge'), ask = (m: object) => h.b.command({ name: 'forge', ...m })
  ask({ action: 'room', name: 'launch', members: ['scout', 'forge'] })
  assert.deepEqual(ask({ action: 'tune', model: 'sonnet', effort: 'high' }), { ok: true })
  assert.deepEqual(h.said, [key, roomKey('forge', 'launch')].map(k => `tune ${k} {"model":"sonnet","effort":"high"}`))
  assert.equal(h.make().pickOf(key)!.effort, 'high')
  ask({ action: 'tune', model: 'none' })
  assert.deepEqual([h.b.pickOf(key)!.model, h.b.pickOf(key)!.effort], [undefined, 'high'])
  assert.match((ask({ action: 'tune', model: 'gpt' }) as { refused: string }).refused, /model must be/)
  assert.equal(h.b.picked(key, { model: 'opus' }), true)
  assert.deepEqual([h.b.pickOf(key)!.model, h.b.pickOf(key)!.effort], ['opus', undefined])
  assert.equal(h.b.picked('C1:1.1', { model: 'opus' }), false)
})

test('the whole chat is kept: across a sum-up, a lost transcript and a restart, once each, and it can be searched', () => {
  const h = hub(), keep = (b = h.b) => { for (const _ of [1, 2, 3]) b.jobs.find(j => j.name === 'bot chats')!.run(1) }
  h.talk.page = 1
  const read = (more: object = {}, b = h.b) => b.command({ action: 'history', name: 'scout', ...more }) as { lines: { text: string }[]; total: number; found: { n: number; text: string }[] }
  h.now.busy.add(botKey('scout'))
  keep()
  assert.equal(read().total, 0)
  h.now.busy.clear()
  keep()
  keep()
  assert.deepEqual(read().lines.map(l => l.text), ['hello', 'hi'])
  h.talk.entries.push({ kind: 'asked', at: 3, text: 'Plan the Pricing page' }, { kind: 'step', at: 4, id: 'a', tool: 'Bash', title: 'Look', detail: '' }, { kind: 'note', at: 5, text: 'Planned' })
  keep()
  h.talk.session = 's2'
  h.talk.entries = [{ kind: 'asked', at: 6, text: 'and now?' }]
  const again = h.make()
  keep(again)
  assert.deepEqual(read({}, again).lines.map(l => l.text), ['hello', 'hi', 'Plan the Pricing page', 'Planned', 'and now?'])
  assert.deepEqual([read({ last: 1 }).lines.map(l => l.text), read({ last: 1 }).total], [['and now?'], 5])
  assert.deepEqual(read({ find: 'page PLAN' }).found.map(f => [f.n, f.text]), [[2, 'Plan the Pricing page']])
  const bot = h.b.toolFor(botKey('scout'), () => [])!
  assert.match(bot.search({ query: 'pricing' }), /^1 found.*\n\n#2 \[.*\] owner: Plan the Pricing page$/s)
  assert.match(bot.search({ around: 2 }), /#1 .*hi\n\n#2 .*\n\n#3 .*scout|bot: Planned/s)
  assert.match(bot.search({ query: 'nowhere' }), /^Nothing has all/)
  assert.match((h.b.command({ action: 'history', name: '../x' }) as { refused: string }).refused, /short lowercase/)
})

test('a room keeps every line too, past what the hub holds for its turns', () => {
  const h = hub()
  h.b.command({ action: 'room', name: 'launch', members: ['scout', 'forge'] })
  h.b.command({ action: 'say-room', name: 'launch', text: 'ship the invoice fix' })
  const read = (more: object = {}) => h.b.command({ action: 'history', name: 'launch', room: true, ...more }) as { lines: { by: string }[]; total: number; found: { text: string }[] }
  assert.deepEqual([read().lines.map(l => l.by), read().total], [['you'], 1])
  assert.equal(read({ find: 'invoice' }).found.length, 1)
  assert.match(h.b.toolFor(roomKey('scout', 'launch'), () => [])!.search({ query: 'invoice' }), /^1 found/)
})

test('files go with a message to a bot and to every seat of a room, and the kept line names them', () => {
  const h = hub(), files = ['bot-scout_/a.png']
  h.b.command({ action: 'say', name: 'scout', text: 'look', files })
  h.b.command({ action: 'say', name: 'scout', text: '', files })
  assert.deepEqual(h.said, [`${botKey('scout')} look + bot-scout_/a.png`, `${botKey('scout')} Sharing files. + bot-scout_/a.png`])
  assert.match((h.b.command({ action: 'say', name: 'scout', text: ' ', files: [] }) as { refused: string }).refused, /empty/)
  h.b.command({ action: 'room', name: 'launch', members: ['scout', 'forge'] })
  h.b.command({ action: 'say-room', name: 'launch', text: 'see this', files })
  assert.match(h.sent.at(-1)!.task.content, /> see this\n> \[saved bot-scout_\/a\.png\]/)
  const { lines } = h.b.command({ action: 'history', name: 'launch', room: true }) as { lines: object[] }
  assert.deepEqual((lines[0] as { files: object[] }).files, [{ name: 'a.png', ref: 'bot-scout_/a.png' }])
})
