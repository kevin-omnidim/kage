import { test } from 'node:test'
import assert from 'node:assert/strict'
import { forEar, botFile, botKey, botOf, botPlace, isSilent, mailTask, MAX_HOPS, parseBot, roomKey, sendRefusal, type Mail } from '../bots.ts'
import { sessionKey } from '../conversations.ts'
import { askedByOwner, senderOf } from '../gate.ts'
import { rotateDue } from '../thread-rotate.ts'
import { botScreen, chatView } from '../bot-screen.ts'
import { chatEntries, ranOn } from '../chat.ts'

const mail = (over: Partial<Mail> = {}): Mail => ({ id: 'm1', kind: 'ask', from: 'scout', fromKey: botKey('scout'), to: 'forge', toKey: botKey('forge'), text: 'yes, deploy it', hops: 1, chain: 'c1', ...over })

test('a bot key and the key its conversation gives are the same, in its chat and in a room', () => {
  for (const key of [botKey('forge'), roomKey('forge', 'launch')]) {
    const { conversation, lane } = botPlace(key)!
    assert.equal(sessionKey(conversation, { lane }), key)
  }
  assert.deepEqual(botOf(roomKey('forge', 'launch')), { bot: 'forge', room: 'launch' })
  assert.equal(botOf('mac:0b1c2d'), undefined)
})

test('a bot file round-trips, and a bad heartbeat is named', () => {
  const b = parseBot('scout', botFile('Watches vendors'))
  assert.ok(!('error' in b) && b.about === 'Watches vendors' && b.heartbeat && b.persona === 'Watches vendors')
  assert.match((parseBot('scout', '---\nheartbeat: hourly\n---\nx') as { error: string }).error, /cron line/)
  assert.ok('error' in parseBot('shared', botFile('x')))
})

test("a message from a bot keeps the owner's tools but is never the owner's yes", () => {
  const t = mailTask(mail())
  assert.equal(senderOf(t), 'owner')
  assert.equal(askedByOwner(t), false)
})

test('a bot chat never rotates into a new session, a Slack thread still does', () => {
  assert.equal(rotateDue(botKey('forge'), 900_000, 200_000), false)
  assert.equal(rotateDue('CTEST1:1.1', 900_000, 200_000), true)
})

test('a send is refused to itself, to an unknown bot, past the hop cap and past the open cap', () => {
  const ok = { to: 'forge', from: 'scout', text: 'hi', peers: ['forge'], hops: 0, open: 0 }
  assert.equal(sendRefusal(ok), undefined)
  assert.match(sendRefusal({ ...ok, to: 'nobody' })!, /Bots: forge/)
  for (const bad of [{ to: 'scout' }, { hops: MAX_HOPS }, { open: 8 }, { text: ' ' }]) assert.match(sendRefusal({ ...ok, ...bad })!, /^refused/)
})

test('the screen hides a silent wake whole, shows a useful one with its reason, and skips what was typed here', () => {
  assert.equal(isSilent('Nothing new.\n[SILENT]'), true)
  assert.equal(isSilent('It said [SILENT] once'), false)
  const line = (type: string, content: unknown) => JSON.stringify({ type, timestamp: '2026-12-22T05:00:00Z', message: { content } })
  const task = (body: string) => line('user', `<channel source="kage" channel="mac" place="Bot forge">\n${body}\n</channel>`)
  const says = (text: string) => line('assistant', [{ type: 'text', text }])
  const run = 'Scheduled run of job beat-forge (0 10 * * *), set up earlier in this thread. Nobody wrote a new message.\nHeartbeat.'
  const at = Date.parse('2026-12-22T05:00:00Z')
  const s = botScreen()
  s.typed('hello')
  assert.deepEqual(s.show(chatEntries([task('From the owner, typed in the terminal: hello'), says('hi'), task(run), says('[SILENT]')], x => x)), [{ by: 'bot', text: 'hi', at }])
  assert.deepEqual(s.settle(), [])
  const step = line('assistant', [{ type: 'tool_use', id: 't', name: 'Bash', input: { command: 'ls' } }])
  assert.deepEqual(s.show(chatEntries([task(run), says('Let me look.'), step, says('[SILENT]')], x => x)), [])
  assert.deepEqual(s.settle(), [])
  assert.deepEqual(s.show(chatEntries([task(mailTask(mail({ kind: 'answer', from: 'scout', text: 'done' })).content), says('Scout is done')], x => x)), [])
  assert.deepEqual(s.settle(), [{ by: 'wake', text: 'scout answers: > done', at }, { by: 'bot', text: 'Scout is done', at }])
  const busy = chatEntries([task(run), says('One moment.')], x => x)
  assert.deepEqual(chatView(busy, true), { lines: [] })
  assert.deepEqual(chatView(busy, false).lines.map(l => l.by), ['wake', 'bot'])
  const working = chatView(chatEntries([says('hi'), step], x => x), true)
  assert.deepEqual(working.lines, [{ by: 'bot', text: 'hi', at }])
  assert.ok(working.doing)
})

test('the model and effort shown are those of the newest answer, never of a made-up one', () => {
  const line = (model: string, effort?: string) => JSON.stringify({ type: 'assistant', effort, message: { model } })
  assert.deepEqual(ranOn([line('claude-opus-5-6', 'medium'), line('claude-sonnet-5-6', 'high'), line('<synthetic>'), 'cut "assistant"']), { model: 'claude-sonnet-5-6', effort: 'high' })
  assert.equal(ranOn([]), undefined)
})

test('while a bot works, the view names the step it waits for, not the last one it started', () => {
  const at = Date.parse('2026-12-22T05:00:00Z'), step = (id: string, title: string, n: number) => ({ kind: 'step' as const, at: at + n, id, tool: 'Bash', title, detail: '' })
  const asked = { kind: 'asked' as const, at, text: 'why?' }, done = (of: string) => ({ kind: 'result' as const, at: at + 9, of, text: '', failed: false, images: 0 })
  const lost = step('old', 'Cut off', -5)
  const entries = [lost, asked, step('a', 'Search the logs', 1), step('b', 'Read the docs', 2), done('b')]
  assert.deepEqual(chatView(entries, true), { lines: [{ by: 'you', text: 'why?', at }], doing: 'Search the logs', since: at + 1 })
  assert.equal(chatView([...entries, done('a')], true).doing, 'Read the docs')
  assert.equal(chatView(entries, false).doing, undefined)
})

test('a line for the ear is kept apart from the text for reading', () => {
  assert.deepEqual(forEar('🔊 good | the big switch | [chuckle] It is live. Shall I tell them?\n\nIt went live at 3.'), { text: 'It went live at 3.', say: [{ tone: 'good', topic: 'the big switch', text: '[chuckle] It is live. Shall I tell them?' }] })
  assert.deepEqual(forEar('🔊 @forge plain | hello | Hi, I am Dev.\n🔊 @atlas good || Hi [laugh] there.'), { text: 'Hi, I am Dev.\n\nHi there.', say: [{ who: 'forge', tone: 'plain', topic: 'hello', text: 'Hi, I am Dev.' }, { who: 'atlas', tone: 'good', text: 'Hi [laugh] there.' }] })
  assert.deepEqual(forEar('🔊 It works | now'), { text: 'now', say: [{ tone: 'plain', text: 'now' }] })
  assert.deepEqual(forEar('No line. | a | b |'), { text: 'No line. | a | b |' })
})
