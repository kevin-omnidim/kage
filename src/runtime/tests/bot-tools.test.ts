import { test } from 'node:test'
import assert from 'node:assert/strict'
import { askedFirst, botTools } from '../tools/bot-tools.ts'
import type { KageTool, ToolContext } from '../kage-tools.ts'

const tool = (name: string): KageTool => ({ name, description: '', shape: {}, run: async () => ({ text: 'ran' }) })
const context = (persona: boolean, asks: unknown[]) => ({ o: persona ? { persona: { name: 'forge', send: (to: string) => to === 'scout' ? 'Sent to scout.' : 'refused: no bot', search: () => 'found' } } : {}, ownerAsks: () => asks, s: { describe: () => ({}) } }) as unknown as ToolContext

test("a bot's acting tools run only on the owner's own message, and its reads always run", async () => {
  const run = async (persona: boolean, asks: unknown[], name: string) => (await askedFirst(context(persona, asks))(tool(name)).run({})).text
  for (const name of ['set_setting', 'manage_kagelet', 'phone', 'post_as_owner', 'message_people']) {
    assert.match(await run(true, [], name), /^refused/)
    assert.equal(await run(true, [{}], name), 'ran')
    assert.equal(await run(false, [], name), 'ran')
  }
  assert.equal(await run(true, [], 'slack_read'), 'ran')
})

test('message_bot is there only for a bot, and a refusal is an error', async () => {
  assert.deepEqual(botTools(context(false, [])), [])
  const [t] = botTools(context(true, []))
  assert.deepEqual(await t!.run({ to: '@Scout', text: 'hi' }), { text: 'Sent to scout.' })
  assert.equal((await t!.run({ to: 'x', text: 'hi' })).isError, true)
})

test('a manager runs bots, sessions and kagelets unasked, and still waits for the owner to post, phone or change settings', async () => {
  const manage = { bots: () => 'done', stop: () => 'done', sessions: async () => 'done', write: async () => 'refused: gone' }
  const run = async (asks: unknown[]) => {
    const c = context(true, asks)
    c.o.persona!.manage = manage
    c.s.optional = () => c.s as never
    c.s.describe = () => c.s as never
    return Promise.all(botTools(c).map(askedFirst(c)).map(async t => [t.name, !(await t.run({ to: 'scout', text: 'x' })).isError]))
  }
  assert.deepEqual(await run([]), [['message_bot', true], ['search_chat', true], ['manage_bots', true], ['stop_bot', true], ['sessions', true], ['message_session', false]])
  const c = context(true, [])
  c.o.persona!.manage = manage
  assert.equal((await askedFirst(c)(tool('manage_kagelet')).run({})).text, 'ran')
  for (const name of ['set_setting', 'phone', 'post_as_owner', 'message_people']) assert.match((await askedFirst(c)(tool(name)).run({})).text, /^refused/)
})
