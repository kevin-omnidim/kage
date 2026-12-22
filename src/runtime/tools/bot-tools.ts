import type { KageTool, ToolContext } from '../kage-tools.ts'

const UNASKED = new Set(['message_bot', 'schedule', 'schedules', 'unschedule', 'tune_job', 'slack_read', 'slack_search', 'db_read', 'gmail_read', 'gmail_search', 'calendar_upcoming', 'browser_tabs', 'browser_read', 'browser_snapshot', 'browser_take_screenshot', 'kagelets', 'waiting', 'log_prod_write', 'flag_knowledge'])
export const askedFirst = (c: ToolContext) => (tool: KageTool): KageTool => !c.o.persona || UNASKED.has(tool.name) ? tool : {
  ...tool,
  run: async args => c.ownerAsks().length ? tool.run(args) : { isError: true, text: `refused: ${tool.name} needs the owner's own message in this chat, and this turn came from a schedule, a room or another bot. Say what you want to do and let the owner answer.` },
}

export function botTools(c: ToolContext): KageTool[] {
  const bot = c.o.persona
  return bot ? [{
    name: 'message_bot',
    description: 'Send a message to another of the owner\'s bots. It returns at once: the other bot works in its own chat, and its answer comes back here later as a message. It does not see this chat, so give it the goal, what is known and what you want back.',
    shape: { to: c.s.describe('the bot\'s name'), text: c.s.describe('the message, complete on its own') },
    async run(args) {
      const said = bot.send(String(args.to).trim().replace(/^@/, '').toLowerCase(), String(args.text))
      return { text: said, ...said.startsWith('refused') && { isError: true as const } }
    },
  }] : []
}
