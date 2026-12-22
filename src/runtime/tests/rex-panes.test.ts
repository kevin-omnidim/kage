import { test } from 'node:test'
import assert from 'node:assert/strict'
import { chmodSync, mkdtempSync, readFileSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { setTimeout as sleep } from 'node:timers/promises'
import { rexPanes } from '../rex-panes.ts'
import type { Runner } from '../../core/sessions.ts'

function fakeRex(sessions: string) {
  const dir = mkdtempSync(join(tmpdir(), 'rex-')), calls = join(dir, 'calls'), bin = join(dir, 'rex')
  writeFileSync(bin, `#!/bin/sh
printf '%s' "$*" | tr '\\n' '|' >> '${calls}'; echo >> '${calls}'
case "$1 $2" in
  "ls --json") echo '${sessions}' ;;
  "new "*) echo '{"session_id":"session:s1","initial_windows":[{"window_id":"window:w1"}]}' ;;
  "window new") echo '{"window_id":"window:w2"}' ;;
esac
`)
  chmodSync(bin, 0o755)
  return { bin, calls: () => readFileSync(calls, 'utf8').trim().split('\n') }
}

const inner = (seen: string[]): Runner => ({ start: k => seen.push(`start ${k}`), stop: k => seen.push(`stop ${k}`), lastActivity: () => 7, busy: () => false })

test('each session opens a labelled tab in the Soul session and closes it when the session stops; stale Soul panes from the last hub go first', async () => {
  const rex = fakeRex('{"sessions":[{"session_id":"session:old","label":"Soul"}]}'), seen: string[] = []
  const r = rexPanes(inner(seen), { on: true, rex: rex.bin, kage: '/k/setup.sh', title: 'Soul', placeOf: k => (k === 'C1:1.1' ? "#ops 'x'" : 'DM') })
  r.start('C1:1.1', 'id1')
  r.start('D1:2.2', 'id2')
  r.stop('C1:1.1')
  await sleep(500)
  assert.deepEqual(seen, ['start C1:1.1', 'start D1:2.2', 'stop C1:1.1'])
  assert.equal(r.lastActivity('x'), 7)
  const c = rex.calls()
  assert.equal(c[1], 'kill session:old')
  assert.match(c[3]!, /^window new Soul · #ops 'x' -s session:old --focus=false --json -- sh -c .* kage-pane \/k\/setup.sh C1:1\.1 Soul · #ops 'x' /s)
  assert.match(c.at(-1)!, /^window close window:w2$/)
})

test('with no Soul session, the first pane makes one', async () => {
  const rex = fakeRex('{"sessions":[]}')
  const r = rexPanes(inner([]), { on: true, rex: rex.bin, kage: '/k', title: 'Soul', placeOf: () => 'DM' })
  r.start('D1:2.2', 'id2')
  await sleep(400)
  assert.match(rex.calls().at(-1)!, /^new Soul --window Soul · DM --json -- sh -c/)
})
