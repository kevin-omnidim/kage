import { test } from 'node:test'
import assert from 'node:assert/strict'
import { comingUp, goodMorning, handOver, isVerdict, leadIn, mayLook, MOST_A_DAY, norm, seenAs, speech } from '../talk-rules.ts'

test('sentences come out as soon as each one ends, and marks are never spoken', () => {
  assert.deepEqual(speech('It is live. It went', false), { sentences: ['It is live.'], work: false })
  assert.deepEqual(speech('It is live. It went out at 3.45 today.', true).sentences, ['It is live.', 'It went out at 3.45 today.'])
  assert.deepEqual(speech("On it, I'll check. [WORK]", true), { sentences: ["On it, I'll check."], work: true })
  assert.deepEqual(speech("On it, I'll check. [WO", false), { sentences: ["On it, I'll check."], work: false })
  assert.deepEqual(speech('[WORK]', true), { sentences: [], work: true })
  assert.deepEqual(speech('**Yes**, `it` is.', true).sentences, ['Yes, it is.'])
})

test('a yes or no after a question always reaches the working bot, whatever the quick voice thinks', () => {
  assert.equal(isVerdict('Yes, do it.', 'Shall I send it?'), true)
  assert.equal(isVerdict('haan', 'Shall I send it?'), true)
  assert.equal(isVerdict('Okay thanks', 'It is sent.'), false)
  assert.equal(isVerdict('What is next', 'Shall I send it?'), false)
})

test("the owner's own words are handed over unchanged, with the quick talk before them", () => {
  assert.equal(handOver('send it', []), 'send it')
  const text = handOver('send it', [{ at: 1, by: 'you', text: 'who has it' }, { at: 2, by: 'bot', text: 'Dev\nhas it.' }], 'Ana')
  assert.ok(text.startsWith('send it\n\n') && text.includes('> Ana: who has it') && text.includes('> Your quick voice: Dev has it.'))
})

test('a meeting is announced in the ten minutes before it, on its own day only', () => {
  const brief = '# x\n## Coming up\n- 2026-12-24 17:30 Sync with Jo\n- 2026-12-25 09:00 Rush\n\n## Other\n- 2026-12-24 17:31 no\n'
  const at = (h: number, m: number) => new Date(2026, 11, 24, h, m)
  assert.equal(comingUp(brief, '2026-12-24', at(17, 22))?.text, 'In 8 minutes: Sync with Jo')
  assert.equal(comingUp(brief, '2026-12-24', at(17, 29))?.text, 'In 1 minute: Sync with Jo')
  assert.equal(comingUp(brief, '2026-12-24', at(17, 10)), undefined)
  assert.equal(comingUp(brief, '2026-12-24', at(17, 30)), undefined)
  assert.equal(comingUp(brief, '2026-12-25', at(17, 22)), undefined)
  assert.equal(comingUp('no such part', '2026-12-24', at(17, 22)), undefined)
})

test('it looks for something to say only when things changed, not too often and not too much in a day', () => {
  const base = { now: 100 * 60_000, back: false, looked: 60 * 60_000, today: 0, same: false }
  assert.equal(mayLook(base), true)
  assert.equal(mayLook({ ...base, same: true }), false)
  assert.equal(mayLook({ ...base, looked: 80 * 60_000 }), false)
  assert.equal(mayLook({ ...base, looked: 85 * 60_000, back: true }), true)
  assert.equal(mayLook({ ...base, today: MOST_A_DAY }), false)
  assert.equal(seenAs([{ id: 'b', name: 'x', state: 'done' }, { id: 'a', name: 'y', state: 'working' }]), 'a working\nb done')
  assert.equal(norm('  What’s UP, Soul?! '), 'what s up soul')
})

test('the morning is said once, on its own day, and not in the night before', () => {
  const file = JSON.stringify({ day: '2026-12-27', say: 'Good morning Ana.', page: '/tmp/m.html' })
  assert.deepEqual(goodMorning(file, '2026-12-27', 9, []), { text: 'Good morning Ana.', page: '/tmp/m.html' })
  assert.equal(goodMorning(file, '2026-12-28', 9, []), undefined)
  assert.equal(goodMorning(file, '2026-12-27', 1, []), undefined)
  assert.equal(goodMorning(file, '2026-12-27', 9, [{ at: 1, by: 'bot', text: 'Good morning Ana.' }]), undefined)
  assert.equal(goodMorning('', '2026-12-27', 9, []), undefined)
  assert.deepEqual(goodMorning(JSON.stringify({ day: '2026-12-27', say: 'Hi.', page: 'https://x.y' }), '2026-12-27', 9, []), { text: 'Hi.' })
})

test('a late answer gets a short lead-in that fits the turn, and a yes or a few words get none', () => {
  assert.equal(leadIn('When is the auditor call?', '', 0), 'Hmm.')
  assert.equal(leadIn('when is the auditor call', '', 1), "Let's see.")
  assert.equal(leadIn('Move the auditor call to Friday.', '', 0), 'Okay.')
  assert.equal(leadIn('Yes, please send it to Jo', 'Shall I send it?', 0), undefined)
  assert.equal(leadIn('Thanks, that is', '', 0), undefined)
})
