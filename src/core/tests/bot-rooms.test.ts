import { test } from 'node:test'
import assert from 'node:assert/strict'
import { giveTurn, newRoom, ownerSays, spoke, type Room } from '../bot-rooms.ts'

function play(r: Room, says: (bot: string, turn: number) => string) {
  const order: string[] = []
  for (let t = giveTurn(r); t; t = giveTurn(r)) { order.push(t.bot); spoke(r, t.bot, says(t.bot, order.length), 0) }
  return order
}

test('everyone answers once, one at a time, and the room goes quiet', () => {
  const r = newRoom(['a', 'b'])
  ownerSays(r, 'what do you think?', 0)
  const t = giveTurn(r)!
  assert.equal(t.bot, 'a')
  assert.equal(giveTurn(r), undefined)
  spoke(r, 'a', 'this', 0)
  assert.deepEqual(giveTurn(r)!.lines.map(l => l.text), ['what do you think?', 'this'])
  spoke(r, 'b', '(pass)', 0)
  assert.equal(giveTurn(r), undefined)
  assert.deepEqual(r.log.map(l => l.who), ['owner', 'a'])
})

test('only the bot the owner names answers, and a bot that is asked by name gets a later round', () => {
  const r = newRoom(['a', 'b', 'c'])
  ownerSays(r, '@b look', 0)
  assert.deepEqual(play(r, (_bot, n) => (n === 1 ? '@c can you check?' : 'ok')), ['b', 'c'])
})

test('two bots that keep calling each other stop at the round cap, and six stop at the turn cap', () => {
  const two = newRoom(['a', 'b'])
  ownerSays(two, 'go', 0)
  assert.ok(play(two, bot => `@${bot === 'a' ? 'b' : 'a'} again`).length <= 6)
  const six = newRoom(['a', 'b', 'c', 'd', 'e', 'f'])
  ownerSays(six, 'go', 0)
  assert.equal(play(six, () => '@a @b @c @d @e @f').length, 10)
})

test('a new line from the owner restarts the room, and the answer still being written is kept', () => {
  const r = newRoom(['a', 'b'])
  ownerSays(r, 'one', 0)
  giveTurn(r)
  ownerSays(r, '@b two', 0)
  spoke(r, 'a', 'late', 0)
  assert.deepEqual(giveTurn(r)!.lines.map(l => l.text), ['one', '@b two', 'late'])
})
