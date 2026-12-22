import { test } from 'node:test'
import assert from 'node:assert/strict'
import { herdrSessions, readSession, writeSession } from '../herdr-sessions.ts'

test('sessions lists agents only, and a message goes to a listed agent, marked as not from the owner', async () => {
  const ran: string[][] = []
  const run = async (args: string[]) => {
    ran.push(args)
    return args[0] === 'ls' ? JSON.stringify({ terminals: [{ address: 't1', agent: 'claude-code', status: 'working', state: 'live', where: 'work / 1' }, { address: 't2', agent: 'zsh', state: 'live' }] }) : 'screen'
  }
  assert.equal(await herdrSessions(run), 't1 claude-code working, in work / 1')
  assert.equal(await readSession('t1', run), 'screen')
  assert.match(await writeSession('t1', 'run the tests', 'soul', run), /^Sent to t1/)
  assert.match(ran.at(-1)![2]!, /^Message from the owner's bot soul\. The owner did not type this/)
  for (const id of ['t2', 't9', '--force']) assert.match(await writeSession(id, 'ls', 'soul', run), /^refused: no agent session/)
  assert.match(await herdrSessions(async () => { throw new Error('Herdr is not on this machine') }), /^refused: Herdr is not/)
})
