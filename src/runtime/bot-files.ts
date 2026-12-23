import { copyFileSync, existsSync, mkdirSync, readdirSync, readFileSync, renameSync, writeFileSync } from 'node:fs'
import { BOT_NAME, botFile, changeBot, parseBot, type Bot, type BotChange } from '../core/bots.ts'

export const botsDir = (dir: string) => `${dir}/bots`
export const sharedFile = (dir: string) => `${botsDir(dir)}/shared.md`
export const wordsFile = (dir: string) => `${botsDir(dir)}/words.txt`
export const readShared = (dir: string) => { try { return readFileSync(sharedFile(dir), 'utf8') } catch { return '' } }

export function readBots(dir: string): { bots: Bot[]; errors: string[] } {
  const bots: Bot[] = [], errors: string[] = []
  let names: string[] = []
  try { names = readdirSync(botsDir(dir)).filter(n => existsSync(`${botsDir(dir)}/${n}/bot.md`)) } catch {}
  for (const name of names.sort()) {
    const b = parseBot(name, readFileSync(`${botsDir(dir)}/${name}/bot.md`, 'utf8'))
    if ('error' in b) errors.push(`${name}: ${b.error}`)
    else bots.push(b)
  }
  return { bots, errors }
}

export function writeBar(dir: string, text: string) {
  const file = `${botsDir(dir)}/.bar.json`
  mkdirSync(botsDir(dir), { recursive: true, mode: 0o700 })
  writeFileSync(`${file}.new`, text, { mode: 0o600 })
  renameSync(`${file}.new`, file)
}

export function addBot(dir: string, name: string, about: string, character?: string, heartbeat?: string): string {
  if (!BOT_NAME.test(name)) throw new Error(`"${name}" must be a short lowercase name: letters, digits, dashes`)
  const file = `${botsDir(dir)}/${name}/bot.md`, text = botFile(about, character, heartbeat), made = parseBot(name, text)
  if ('error' in made) throw new Error(made.error)
  mkdirSync(`${botsDir(dir)}/${name}/memory`, { recursive: true, mode: 0o700 })
  try { writeFileSync(file, text, { mode: 0o600, flag: 'wx' }) } catch { throw new Error(`the bot ${name} exists: edit ${file}`) }
  return file
}

export function editBot(dir: string, name: string, change: BotChange, day: string) {
  const file = `${botsDir(dir)}/${name}/bot.md`, next = changeBot(readFileSync(file, 'utf8'), change, day), read = parseBot(name, next)
  if ('error' in read) throw new Error(read.error)
  copyFileSync(file, `${file}.before`)
  writeFileSync(`${file}.new`, next, { mode: 0o600 })
  renameSync(`${file}.new`, file)
}

export function retireBot(dir: string, name: string, stamp: number): string {
  const kept = `${botsDir(dir)}/.retired/${name}-${stamp}`
  mkdirSync(`${botsDir(dir)}/.retired`, { recursive: true, mode: 0o700 })
  renameSync(`${botsDir(dir)}/${name}`, kept)
  return kept
}
