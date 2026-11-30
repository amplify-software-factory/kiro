#!/usr/bin/env node
/**
 * Usage:
 *   node .kiro/scripts/log-reply-budget.mjs              Stop hook (.kiro/hooks/log-reply-budget.json)
 *   node .kiro/scripts/log-reply-budget.mjs --summary [days]   report for this workspace, default 7 days
 *
 * Stop hook: appends one line per finished turn to .kiro/reply-budget.log, from the credits Kiro records
 * in ~/.kiro/sessions (`usage_summary.promptTurnSummaries[].usage`), so the number is billed credits,
 * not an estimate. A turn whose summary lands after its Stop is logged at the next Stop (deduped by
 * execution id). `toolout` is the one estimate: tool-result characters / 3.6.
 *   2026-10-20T08:29:17Z  credits  33.59  req  41  tools  39  toolout ~38,528 tok  ctx 34%  opus-5.5  sess 2ee9e850  exec 61a8004d
 *
 * Shell Command hooks cost no credits and nothing here enters the model's context. Always exits 0.
 */

import { appendFileSync, existsSync, readFileSync, readdirSync, statSync } from 'node:fs'
import { homedir } from 'node:os'
import { join } from 'node:path'

const CHARS_PER_TOKEN = 3.6
const LONG_TURN_REQUESTS = 30
const LONG_SESSION_TURNS = 60
const SESSIONS_ROOT = join(homedir(), '.kiro', 'sessions')
const WORKSPACE = process.cwd()
const LOG_PATH = join(WORKSPACE, '.kiro', 'reply-budget.log')

const formatCount = (value) => Math.round(value).toLocaleString('en-US')
const shortModel = (model) => (model || 'unknown').replace(/^qdev::/, '').replace(/^claude-/, '')

function readStdin() {
  try {
    return JSON.parse(readFileSync(0, 'utf8') || '{}')
  } catch {
    return {}
  }
}

/** Every session directory two levels under the sessions root, newest transcript first. */
function sessionDirs() {
  const found = []
  if (!existsSync(SESSIONS_ROOT)) return found
  for (const bucket of readdirSync(SESSIONS_ROOT)) {
    let sessions
    try {
      sessions = readdirSync(join(SESSIONS_ROOT, bucket))
    } catch {
      continue
    }
    for (const session of sessions) {
      const dir = join(SESSIONS_ROOT, bucket, session)
      try {
        found.push({ dir, session, modifiedAt: statSync(join(dir, 'messages.jsonl')).mtimeMs })
      } catch {
        /* not a session directory */
      }
    }
  }
  return found.sort((left, right) => right.modifiedAt - left.modifiedAt)
}

function belongsToWorkspace(dir) {
  try {
    const session = JSON.parse(readFileSync(join(dir, 'session.json'), 'utf8'))
    return [...(session.rootPaths || []), ...(session.workspacePaths || [])].includes(WORKSPACE)
  } catch {
    return false
  }
}

/** One record per finished turn: credits, requests, tools, tool-output size, peak context, model. */
function readTurns(dir) {
  const turns = new Map()
  const turnFor = (executionId) => {
    if (!turns.has(executionId)) {
      turns.set(executionId, { executionId, credits: null, requests: 0, tools: 0, toolChars: 0, context: 0, model: null, at: null })
    }
    return turns.get(executionId)
  }

  for (const line of readFileSync(join(dir, 'messages.jsonl'), 'utf8').split('\n')) {
    if (!line) continue
    let entry
    try {
      entry = JSON.parse(line)
    } catch {
      continue
    }
    const payload = entry.payload || {}
    const executionId = payload.executionId
    if (!executionId) continue
    const turn = turnFor(executionId)

    if (payload.type === 'usage_summary') {
      const summaries = payload.promptTurnSummaries || []
      turn.credits = summaries.reduce((sum, summary) => sum + (summary.usage || 0), 0)
      turn.tools = summaries.reduce((sum, summary) => sum + (summary.usedTools || []).length, 0)
      turn.requests = (payload.requestIds || []).length
      turn.at = entry.timestamp
    } else if (payload.type === 'assistant' && payload.reasoningModelId) {
      turn.model = payload.reasoningModelId
    } else if (payload.type === 'tool_result') {
      turn.toolChars += (payload.content || '').length
    } else if (payload.type === 'session_metadata' && payload.key === 'contextUsage') {
      turn.context = Math.max(turn.context, Number(payload.value?.usagePercentage) || 0)
    }
  }
  return [...turns.values()].filter((turn) => turn.credits !== null)
}

function formatLine(turn, session) {
  return (
    `${(turn.at || new Date().toISOString()).replace(/\.\d+Z$/, 'Z')}  ` +
    `credits ${turn.credits.toFixed(2).padStart(6)}  ` +
    `req ${String(turn.requests).padStart(3)}  ` +
    `tools ${String(turn.tools).padStart(3)}  ` +
    `toolout ~${formatCount(turn.toolChars / CHARS_PER_TOKEN)} tok  ` +
    `ctx ${Math.round(turn.context)}%  ` +
    `${shortModel(turn.model)}  ` +
    `sess ${session.replace(/^sess_/, '').slice(0, 8)}  ` +
    `exec ${turn.executionId.slice(0, 8)}\n`
  )
}

function logStop() {
  const { session_id: sessionId } = readStdin()
  const dirs = sessionDirs()
  const target = dirs.find((candidate) => candidate.session === sessionId) || dirs[0]
  if (!target) return

  const logged = existsSync(LOG_PATH) ? readFileSync(LOG_PATH, 'utf8') : ''
  const fresh = readTurns(target.dir).filter((turn) => !logged.includes(`exec ${turn.executionId.slice(0, 8)}`))
  if (fresh.length > 0) appendFileSync(LOG_PATH, fresh.map((turn) => formatLine(turn, target.session)).join(''))
}

function summarize(days) {
  const since = new Date(Date.now() - days * 86_400_000).toISOString()
  const turns = []
  const sessions = []
  for (const { dir, session } of sessionDirs()) {
    if (!belongsToWorkspace(dir)) continue
    const all = readTurns(dir)
    const recent = all.filter((turn) => (turn.at || '') >= since)
    if (recent.length === 0) continue
    turns.push(...recent.map((turn) => ({ ...turn, session })))
    sessions.push({ session, turns: all.length, credits: recent.reduce((sum, turn) => sum + turn.credits, 0) })
  }
  const total = turns.reduce((sum, turn) => sum + turn.credits, 0)
  if (total === 0) return console.log(`No recorded credits in the last ${days} days.`)

  const share = (part) => `${Math.round((100 * part) / total)}%`
  const sumBy = (key) => {
    const groups = new Map()
    for (const turn of turns) {
      const name = key(turn)
      const group = groups.get(name) || { credits: 0, turns: 0, requests: 0 }
      group.credits += turn.credits
      group.turns += 1
      group.requests += turn.requests
      groups.set(name, group)
    }
    return [...groups.entries()]
  }
  const longTurns = turns.filter((turn) => turn.requests > LONG_TURN_REQUESTS)
  const longSessions = sessions.filter((session) => session.turns > LONG_SESSION_TURNS)

  console.log(`Last ${days} days: ${total.toFixed(1)} credits, ${turns.length} turns, ${sessions.length} sessions`)
  console.log('\nby day')
  for (const [day, group] of sumBy((turn) => (turn.at || '').slice(0, 10)).sort()) {
    console.log(`  ${day}  ${group.credits.toFixed(1).padStart(8)}  ${String(group.turns).padStart(4)} turns`)
  }
  console.log('\nby model                     credits  share  turns  credits/request')
  for (const [model, group] of sumBy((turn) => shortModel(turn.model)).sort((a, b) => b[1].credits - a[1].credits)) {
    const perRequest = group.requests ? (group.credits / group.requests).toFixed(2) : '-'
    console.log(`  ${model.padEnd(26)} ${group.credits.toFixed(1).padStart(8)}  ${share(group.credits).padStart(5)}  ${String(group.turns).padStart(5)}  ${perRequest}`)
  }
  console.log(`\nturns > ${LONG_TURN_REQUESTS} requests      ${longTurns.length} of ${turns.length}, ${share(longTurns.reduce((sum, turn) => sum + turn.credits, 0))} of credits`)
  console.log(`sessions > ${LONG_SESSION_TURNS} turns       ${longSessions.length} of ${sessions.length}, ${share(longSessions.reduce((sum, session) => sum + session.credits, 0))} of credits`)
  console.log('\ntop 5 turns')
  for (const turn of [...turns].sort((a, b) => b.credits - a.credits).slice(0, 5)) {
    console.log(`  ${formatLine(turn, turn.session).trimEnd()}`)
  }
}

try {
  const summaryIndex = process.argv.indexOf('--summary')
  if (summaryIndex === -1) logStop()
  else summarize(Number(process.argv[summaryIndex + 1]) || 7)
} catch (error) {
  if (process.argv.includes('--summary')) console.error(`❌ ${error.message}`)
}
process.exit(0)
