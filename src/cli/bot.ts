#!/usr/bin/env node
import { addBot } from '../runtime/bot-files.ts'
import { askHub, DIR, needHub, notRunning } from './home.ts'
import { outputFlags, printJson } from './output.ts'

const [action = '', ...argv] = process.argv.slice(2)
const refuse = (why: string): never => { console.error(why); return process.exit(1) }
const ask = async <T>(question: object): Promise<T> => {
  needHub()
  const r = await askHub<T & { refused?: string }>({ type: 'bot', ...question }).catch((e: Error) => e.message === 'down' ? notRunning() : refuse('Kage did not answer. If it runs older code, kage restart picks up bots.'))
  return r.refused ? refuse(`${r.refused}.`) : r
}
if (action !== 'list' && process.env.KAGE_CLAUDE) refuse('This shell runs inside Kage: only the owner makes bots and rooms, in their own terminal.')

if (action === 'add') {
  const [name = '', ...about] = argv
  if (!name || !about.length) { console.error('Usage: kage bot add <name> <what it is for>'); process.exit(2) }
  try { console.log(`Made ${name}. Its character and wake times are in ${addBot(DIR, name, about.join(' '))}\nTalk to it: kage bot chat ${name}`) } catch (e) { refuse(`${(e as Error).message}.`) }
} else if (action === 'room') {
  const [name = '', ...members] = argv.map(a => a.replace(/^[#@]/, ''))
  if (!name || members.length < 2) { console.error('Usage: kage bot room <room> <bot> <bot> [more bots]'); process.exit(2) }
  await ask({ action: 'room', name, members })
  console.log(`Room ${name}: ${members.join(', ')}. Talk there: kage bot chat '#${name}'`)
} else {
  const out = outputFlags(argv)
  const r = await ask<{ bots: { name: string; about: string; heartbeat?: string }[]; rooms: { name: string; members: string[] }[]; errors: string[] }>({ action: 'list' })
  if (out.json) await printJson({ bots: r.bots.map(({ name, about, heartbeat }) => ({ name, about, heartbeat })), rooms: r.rooms }, out.jq)
  else {
    for (const b of r.bots) console.log(`${b.name}  ${b.about}${b.heartbeat ? `  (wakes ${b.heartbeat})` : '  (no heartbeat)'}`)
    for (const x of r.rooms) console.log(`#${x.name}  ${x.members.join(', ')}`)
    if (!r.bots.length) console.log('No bots yet. Make one: kage bot add <name> <what it is for>')
  }
  for (const e of r.errors) console.error(`Skipped ${e}`)
}
