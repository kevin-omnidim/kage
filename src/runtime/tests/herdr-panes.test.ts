import { test } from 'node:test'
import assert from 'node:assert/strict'
import { chmodSync, mkdtempSync, readFileSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { setTimeout as sleep } from 'node:timers/promises'
import { herdrPanes } from '../herdr-panes.ts'
import type { Runner } from '../../core/sessions.ts'

function fakeHerdr(spaces: string) {
  const dir = mkdtempSync(join(tmpdir(), 'herdr-')), calls = join(dir, 'calls'), bin = join(dir, 'herdr-app')
  writeFileSync(bin, `#!/bin/sh
printf '%s' "$*" | tr '\\n' '|' >> '${calls}'; echo >> '${calls}'
case "$1 $2" in
  "ls ") echo '${spaces}' ;;
  "do space.new") echo '{"space":"sp1","tab":"tb1","terminal":"t1"}' ;;
  "do tab.new") echo '{"tab":"tb2","terminal":"t2"}' ;;
  *) echo '{"ok":true}' ;;
esac
`)
  chmodSync(bin, 0o755)
  const read = () => { try { return readFileSync(calls, 'utf8').trim().split('\n') } catch { return [] } }
  return { bin, calls: read, until: async (last: RegExp) => { for (let i = 0; i < 100 && !last.test(read().at(-1) ?? ''); i++) await sleep(50); return read() } }
}

const inner = (seen: string[]): Runner => ({ start: k => seen.push(`start ${k}`), stop: k => seen.push(`stop ${k}`), lastActivity: () => 7, busy: () => false })

test('each session opens a labelled tab in the Soul space and closes it when the session stops; the last hub\'s Soul space goes first', async () => {
  const h = fakeHerdr('{"spaces":[{"id":"sp0","name":"work"},{"id":"spOld","name":"Soul"}]}'), seen: string[] = []
  const r = herdrPanes(inner(seen), { on: true, herdr: h.bin, kage: '/k/setup.sh', title: 'Soul', placeOf: k => (k === 'C1:1.1' ? "#ops 'x'" : 'DM') })
  r.start('C1:1.1', 'id1')
  r.stop('C1:1.1')
  const c = await h.until(/^do tab\.close/)
  assert.deepEqual(seen, ['start C1:1.1', 'stop C1:1.1'])
  assert.equal(r.lastActivity('x'), 7)
  assert.equal(c[1], 'do space.close --id spOld --confirmed true')
  assert.match(c[3]!, /^do tab\.new --name Soul · #ops 'x' --space spOld --folder \S+ --argv \["sh","-c",".*","kage-pane","\/k\/setup.sh","C1:1\.1","Soul · #ops 'x'",".*herdr-app"\] --focus false$/)
  assert.equal(c.at(-1), 'do tab.close --id tb2 --confirmed true')
})

test('with no Soul space, the first session makes one; off, the runner is left as it is', async () => {
  const h = fakeHerdr('{"spaces":[]}'), base = inner([])
  assert.equal(herdrPanes(base, { herdr: h.bin, kage: '/k', title: 'Soul', placeOf: () => 'DM' }), base)
  herdrPanes(base, { on: true, herdr: h.bin, kage: '/k', title: 'Soul', placeOf: () => 'DM' }).start('D1:2.2', 'id2')
  assert.match((await h.until(/^do space\.new/)).at(-1)!, /^do space\.new --name Soul --folder \S+ --tab Soul · DM --argv \[.*\] --focus false$/)
})
