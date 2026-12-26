import { test } from 'node:test'
import assert from 'node:assert/strict'
import { spawn } from 'node:child_process'
import { chmodSync, mkdirSync, mkdtempSync, readFileSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { createInterface } from 'node:readline'

const brain = (body: string) => `#!${process.execPath}
require('node:readline').createInterface({ input: process.stdin }).on('line', l => {
  const o = JSON.parse(l); if (o.type !== 'user') return console.log(JSON.stringify({ type: 'result' }))
  const say = text => console.log(JSON.stringify({ type: 'stream_event', event: { delta: { type: 'text_delta', text } } })), end = () => console.log(JSON.stringify({ type: 'result' }))
  ${body}
})`
async function talk(body: string, orders: object[]) {
  const dir = mkdtempSync(join(tmpdir(), 'talk-')), claude = join(dir, 'claude.cjs')
  mkdirSync(join(dir, 'bots/scout'), { recursive: true })
  writeFileSync(claude, brain(body)); chmodSync(claude, 0o755)
  const p = spawn(process.execPath, [new URL('../talk.ts', import.meta.url).pathname], { env: { PATH: '/usr/bin:/bin', HOME: dir, KAGE_DIR: dir, KAGE_TALK_CLAUDE: claude, KAGE_TALK_OWNER: 'Ana' }, stdio: ['pipe', 'pipe', 'inherit'] })
  const out: { id?: number; say?: string; done?: true; work?: string; skip?: true }[] = []
  for (const o of orders) { p.stdin.write(`${JSON.stringify(o)}\n`); if ('warm' in o) await new Promise(r => setTimeout(r, 700)) }
  for await (const l of createInterface({ input: p.stdout })) { out.push(JSON.parse(l)); if (out.at(-1)!.done) break }
  p.stdin.end()
  return { out, kept: () => readFileSync(join(dir, 'bots/scout/talk.jsonl'), 'utf8') }
}

test('an answer from the notes is said and kept, and the working bot is not disturbed', async () => {
  const { out, kept } = await talk(`say('It is live. '); say('Since noon.'); end()`, [{ warm: 'scout' }, { id: 1, said: 'Is it live?' }])
  assert.deepEqual(out, [{ id: 1, say: 'It is live.' }, { id: 1, say: 'Since noon.' }, { id: 1, done: true }])
  assert.match(kept(), /Is it live\?[\s\S]*Since noon/)
})

test('a yes to something the notch brought up reaches the working bot with what it was about, even when the quick voice marks nothing', async () => {
  const { out } = await talk(`say('Will do.'); end()`, [{ check: 'scout', nudged: 'Shall I send the price to Jo?', opened: true }, { warm: 'scout' }, { id: 1, said: 'Yes, do it' }])
  assert.match(out.at(-1)!.work!, /^Yes, do it\n\n[\s\S]*Shall I send the price to Jo\?/)
})

test('when the quick voice breaks, the words still reach the working bot', async () => {
  const { out } = await talk('process.exit(1)', [{ warm: 'scout' }, { id: 1, said: 'Is it live?' }])
  assert.deepEqual(out.at(-1), { id: 1, done: true, work: 'Is it live?' })
})

test('a late answer starts with one lead-in that is not kept, and a quick one has none', async () => {
  const late = await talk(`setTimeout(() => { say('It is live. '); say('Since noon.'); end() }, 900)`, [{ warm: 'scout' }, { id: 1, said: 'Is the new page live?' }])
  assert.deepEqual(late.out, [{ id: 1, say: 'Hmm.', lead: true }, { id: 1, say: 'It is live.' }, { id: 1, say: 'Since noon.' }, { id: 1, done: true }])
  assert.doesNotMatch(late.kept(), /Hmm/)
  const quick = await talk(`say('It is live.'); end()`, [{ warm: 'scout' }, { id: 1, said: 'Is the new page live?' }])
  assert.equal(quick.out.some(o => 'lead' in o), false)
})

test('with an open microphone, words for someone else are dropped: not said, not kept, not handed over', async () => {
  const other = await talk(`say('[SKIP]'); end()`, [{ warm: 'scout' }, { id: 1, said: 'And now the weather for Pune', open: true }])
  assert.deepEqual(other.out, [{ id: 1, done: true, skip: true }])
  assert.throws(other.kept)
})
