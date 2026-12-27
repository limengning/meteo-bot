// MCP stdio server: draft-based editing of local .docx via the python-docx engine.
// Protocol: newline-delimited JSON-RPC 2.0 (MCP). Draft model: open -> apply_ops -> save.
// Edits accumulate as a verbatim op log; save replays the log on the real document with the
// same index rules as the server projection, then replaces the file with sha256 conflict checks.
import { spawn } from 'node:child_process'
import { createHash } from 'node:crypto'
import { existsSync } from 'node:fs'
import { readFile, rename, rm } from 'node:fs/promises'
import { createInterface } from 'node:readline'
import { resolve } from 'node:path'

const ENGINE = resolve(import.meta.dirname, 'engine.py')
// Engine locations, first match wins: ORCA_WORD_ENGINE override, a dev build next to this server
// (server/engine/<platform>/word-engine, gitignored), or the app's shared engine resource
// (<resources>/office-engine/<platform>/word-engine, four levels above this folder in both the
// packaged app and a checkout). Last resort: the system Python running engine.py.
const SERVER_DIR = import.meta.dirname
const ENGINE_PLATFORM = process.platform === 'win32' ? 'win' : process.platform === 'darwin' ? 'mac' : 'linux'
const ENGINE_EXE = process.platform === 'win32' ? 'word-engine.exe' : 'word-engine'
const BUNDLED_ENGINE = resolve(SERVER_DIR, 'engine', ENGINE_PLATFORM, 'word-engine', ENGINE_EXE)
const APP_ENGINE = resolve(SERVER_DIR, '..', '..', '..', '..', 'office-engine', ENGINE_PLATFORM, 'word-engine', ENGINE_EXE)

function resolveEngineCommand() {
  if (process.env.ORCA_WORD_ENGINE) {
    return { command: process.env.ORCA_WORD_ENGINE, args: [], engine: 'override' }
  }
  const envDir = process.env.ORCA_WORD_ENGINE_DIR
  if (envDir) {
    return {
      command: resolve(envDir, ENGINE_PLATFORM, 'word-engine', ENGINE_EXE),
      args: [],
      engine: 'app-env'
    }
  }
  if (existsSync(BUNDLED_ENGINE)) {
    return { command: BUNDLED_ENGINE, args: [], engine: 'bundled' }
  }
  if (existsSync(APP_ENGINE)) {
    return { command: APP_ENGINE, args: [], engine: 'app-engine' }
  }
  const python = process.platform === 'win32' ? 'python' : 'python3'
  return { command: python, args: [ENGINE], engine: 'system-python' }
}

const ENGINE_COMMAND = resolveEngineCommand()
const ENGINE_TIMEOUT_MS = 30_000
const READ_BLOCKS_MAX = 100
const SERVER_VERSION = '0.1.0'
const MCP_VERSIONS = ['2024-11-05', '2025-03-26', '2025-06-18']
const MCP_VERSION_DEFAULT = '2025-06-18'

const PATH_SCHEMA = {
  type: 'string',
  description: 'Absolute path of the .docx file'
}

const TOOLS = [
  {
    name: 'word_read_context',
    description:
      'Open a local .docx and return its draft state: revision, block count, pending edits, saved/stale flags, available paragraph styles. Call this first for any file.',
    inputSchema: {
      type: 'object',
      properties: {
        path: PATH_SCHEMA,
        discardPendingEdits: {
          type: 'boolean',
          description:
            'Reload the file from disk and drop the draft\'s pending edits. Only needed after a conflict (stale: true).'
        }
      },
      required: ['path'],
      additionalProperties: false
    }
  },
  {
    name: 'word_read_blocks',
    description:
      'Read blocks (paragraphs and tables) of an open .docx draft, in document order. Paragraph text is editable; tables are read-only in this version. At most 100 blocks per call.',
    inputSchema: {
      type: 'object',
      properties: {
        path: PATH_SCHEMA,
        start: { type: 'integer', minimum: 0, description: 'First block index, default 0' },
        end: {
          type: 'integer',
          minimum: 0,
          description: 'Last block index (inclusive), default start+99'
        }
      },
      required: ['path'],
      additionalProperties: false
    }
  },
  {
    name: 'word_apply_ops',
    description:
      'Atomically apply text edits to a draft. Ops run in order; later ops see earlier results, and indices are positions in the draft as read (the op log replays the same way at save). The whole batch fails on any invalid op. Only plain text paragraphs are editable; blocks containing hyperlinks, images or fields are refused.',
    inputSchema: {
      type: 'object',
      properties: {
        path: PATH_SCHEMA,
        expectedRevision: {
          type: 'integer',
          minimum: 0,
          description: 'Revision the edits were decided against'
        },
        operationId: {
          type: 'string',
          description: 'Unique id for this batch; repeating one is refused'
        },
        ops: {
          type: 'array',
          maxItems: 200,
          items: {
            type: 'object',
            oneOf: [
              {
                type: 'object',
                properties: {
                  type: { const: 'set_text' },
                  index: { type: 'integer', minimum: 0 },
                  text: { type: 'string' }
                },
                required: ['type', 'index', 'text'],
                additionalProperties: false
              },
              {
                type: 'object',
                properties: {
                  type: { const: 'insert_paragraph' },
                  afterIndex: {
                    type: 'integer',
                    minimum: -1,
                    description: '-1 inserts before the first block'
                  },
                  text: { type: 'string' },
                  style: {
                    type: 'string',
                    description: 'Style name from word_read_context, e.g. "Heading 1"; default body text'
                  }
                },
                required: ['type', 'afterIndex', 'text'],
                additionalProperties: false
              },
              {
                type: 'object',
                properties: {
                  type: { const: 'delete_block' },
                  index: { type: 'integer', minimum: 0, description: 'Paragraph blocks only' }
                },
                required: ['type', 'index'],
                additionalProperties: false
              }
            ]
          }
        }
      },
      required: ['path', 'expectedRevision', 'operationId', 'ops'],
      additionalProperties: false
    }
  },
  {
    name: 'word_check',
    description:
      'Advisory check of a draft: pending ops, stale flag, guarded (hyperlink/image) and read-only table blocks.',
    inputSchema: {
      type: 'object',
      properties: { path: PATH_SCHEMA },
      required: ['path'],
      additionalProperties: false
    }
  },
  {
    name: 'word_save',
    description:
      'Save the draft to the file: the engine replays the op log on the real document, reopens the result to validate, then the server replaces the file atomically. Refused when the file changed on disk since it was opened (conflict); recover with word_read_context and discardPendingEdits: true.',
    inputSchema: {
      type: 'object',
      properties: {
        path: PATH_SCHEMA,
        expectedRevision: { type: 'integer', minimum: 0, description: 'Revision to save' }
      },
      required: ['path', 'expectedRevision'],
      additionalProperties: false
    }
  }
]

class ToolError extends Error {}

const drafts = new Map()
const draftKey = (p) => (process.platform === 'win32' ? p.toLowerCase() : p)
const sha256 = async (p) => createHash('sha256').update(await readFile(p)).digest('hex')

function runEngine(payload) {
  return new Promise((resolvePromise, rejectPromise) => {
    const child = spawn(ENGINE_COMMAND.command, ENGINE_COMMAND.args, {
      env: { ...process.env, PYTHONIOENCODING: 'utf-8' },
      windowsHide: true
    })
    let out = ''
    let err = ''
    const timer = setTimeout(() => {
      child.kill()
      rejectPromise(new ToolError(`engine timed out after ${ENGINE_TIMEOUT_MS} ms`))
    }, ENGINE_TIMEOUT_MS)
    child.stdout.on('data', (d) => (out += d))
    child.stderr.on('data', (d) => (err += d))
    child.on('error', (e) => {
      clearTimeout(timer)
      rejectPromise(new ToolError(`cannot start engine (${ENGINE_COMMAND.engine}): ${e.message}`))
    })
    child.on('close', (code) => {
      clearTimeout(timer)
      let parsed
      try {
        parsed = JSON.parse(out)
      } catch {
        rejectPromise(
          new ToolError(
            `engine produced no result (exit ${code})${err.trim() ? `: ${err.trim().slice(-400)}` : ''}`
          )
        )
        return
      }
      if (parsed.ok) {resolvePromise(parsed)}
      else {rejectPromise(new ToolError(parsed.error || 'engine failed'))}
    })
    child.stdin.end(JSON.stringify(payload))
  })
}

async function openDraft(rawPath) {
  if (typeof rawPath !== 'string' || rawPath.trim() === '') {
    throw new ToolError('path must be a non-empty string')
  }
  const abs = resolve(rawPath)
  if (!/\.docx$/i.test(abs)) {throw new ToolError(`not a .docx file: ${abs}`)}
  const key = draftKey(abs)
  const digest = await sha256(abs).catch((e) => {
    throw new ToolError(`cannot read ${abs}: ${e.code === 'ENOENT' ? 'file not found' : e.message}`)
  })
  const draft = drafts.get(key)
  if (draft && draft.baseDigest === digest) {return { draft, abs }}
  if (draft && draft.pendingOps > 0) {
    draft.stale = true
    return { draft, abs }
  }
  if (!draft) {
    const fresh = {
      revision: 0,
      pendingOps: 0,
      ops: [],
      lastOperationId: null,
      stale: false,
      blocks: [],
      styles: [],
      baseDigest: digest
    }
    await refreshDraft(fresh, abs, digest)
    drafts.set(key, fresh)
    return { draft: fresh, abs }
  }
  await refreshDraft(draft, abs, digest)
  return { draft, abs }
}

async function refreshDraft(draft, abs, digest) {
  const read = await runEngine({ action: 'read', path: abs })
  const discarded = draft.pendingOps
  draft.baseDigest = digest
  draft.blocks = read.blocks
  draft.styles = read.styles
  draft.revision = 0
  draft.pendingOps = 0
  draft.ops = []
  draft.lastOperationId = null
  draft.stale = false
  return { discarded }
}

function assertBlockIndex(blocks, index, what) {
  if (!Number.isInteger(index) || index < 0 || index >= blocks.length) {
    throw new ToolError(`${what} index ${index} out of range (draft has ${blocks.length} blocks)`)
  }
}

function applyOpToProjection(blocks, op) {
  if (op.type === 'set_text') {
    assertBlockIndex(blocks, op.index, 'set_text')
    const block = blocks[op.index]
    if (block.kind !== 'paragraph') {
      throw new ToolError(`block ${op.index} is a table; set_text needs a paragraph`)
    }
    if (block.guarded) {
      throw new ToolError(
        `block ${op.index} contains a hyperlink, image or field; edit it in Word instead of replacing its text`
      )
    }
    block.text = op.text
    block.edited = true
    return
  }
  if (op.type === 'insert_paragraph') {
    const after = op.afterIndex
    if (!Number.isInteger(after) || after < -1 || after >= blocks.length) {
      throw new ToolError(`insert_paragraph afterIndex ${after} out of range (-1..${blocks.length - 1})`)
    }
    blocks.splice(after + 1, 0, {
      kind: 'paragraph',
      style: op.style ?? null,
      text: op.text,
      guarded: false,
      inserted: true
    })
    return
  }
  if (op.type === 'delete_block') {
    assertBlockIndex(blocks, op.index, 'delete_block')
    const block = blocks[op.index]
    if (block.kind !== 'paragraph') {
      throw new ToolError(`block ${op.index} is a table; this version cannot delete tables`)
    }
    if (block.guarded) {
      throw new ToolError(`block ${op.index} contains a hyperlink, image or field; deleting it may lose content`)
    }
    blocks.splice(op.index, 1)
    return
  }
  throw new ToolError(`unknown op type: ${op.type}`)
}

async function toolReadContext(args) {
  const { draft, abs } = await openDraft(args.path)
  let discarded = 0
  if (args.discardPendingEdits === true) {
    const digest = await sha256(abs)
    const result = await refreshDraft(draft, abs, digest)
    discarded = result.discarded
  }
  return { ...contextView(abs, draft), styles: draft.styles, ...(discarded > 0 ? { discarded } : {}) }
}

async function toolReadBlocks(args) {
  const { draft, abs } = await openDraft(args.path)
  const total = draft.blocks.length
  const start = args.start ?? 0
  const end = Math.min(args.end ?? start + READ_BLOCKS_MAX - 1, total - 1)
  if (!Number.isInteger(start) || start < 0) {throw new ToolError('start must be a non-negative integer')}
  if (start > end) {throw new ToolError(`empty range (document has ${total} blocks)`)}
  if (end - start + 1 > READ_BLOCKS_MAX) {
    throw new ToolError(`range covers ${end - start + 1} blocks; read at most ${READ_BLOCKS_MAX} per call`)
  }
  return {
    path: abs,
    revision: draft.revision,
    totalBlocks: total,
    start,
    end,
    truncated: end < total - 1,
    nextStart: end < total - 1 ? end + 1 : null,
    blocks: draft.blocks.slice(start, end + 1).map((block, i) => ({ index: start + i, ...block }))
  }
}

async function toolApplyOps(args) {
  const { draft, abs } = await openDraft(args.path)
  if (draft.stale) {
    throw new ToolError('draft is stale: the file changed on disk; re-open with word_read_context and discardPendingEdits: true')
  }
  if (!Number.isInteger(args.expectedRevision) || args.expectedRevision !== draft.revision) {
    throw new ToolError(
      `expectedRevision ${args.expectedRevision} does not match draft revision ${draft.revision}; re-read the file`
    )
  }
  if (typeof args.operationId !== 'string' || args.operationId === '') {
    throw new ToolError('operationId must be a non-empty string')
  }
  if (args.operationId === draft.lastOperationId) {
    throw new ToolError(`operationId ${args.operationId} was already applied`)
  }
  if (!Array.isArray(args.ops) || args.ops.length === 0) {
    throw new ToolError('ops must be a non-empty array')
  }
  for (const op of args.ops) {
    if (typeof op !== 'object' || op === null) {throw new ToolError('each op must be an object')}
    if ((op.type === 'set_text' || op.type === 'insert_paragraph') && typeof op.text !== 'string') {
      throw new ToolError(`${op.type} needs a string text`)
    }
    if (op.type === 'insert_paragraph' && op.style !== undefined && typeof op.style !== 'string') {
      throw new ToolError('insert_paragraph style must be a string')
    }
    if (op.type === 'insert_paragraph' && op.style && !draft.styles.includes(op.style)) {
      throw new ToolError(
        `style not found: "${op.style}" (available: ${draft.styles.slice(0, 12).join(', ')})`
      )
    }
  }
  const projected = structuredClone(draft.blocks)
  for (const op of args.ops) {applyOpToProjection(projected, op)}
  draft.blocks = projected
  draft.ops.push(...structuredClone(args.ops))
  draft.revision += 1
  draft.pendingOps += args.ops.length
  draft.lastOperationId = args.operationId
  return { path: abs, revision: draft.revision, pendingOps: draft.pendingOps, applied: args.ops.length }
}

async function toolCheck(args) {
  const { draft, abs } = await openDraft(args.path)
  const warnings = []
  if (draft.stale) {warnings.push('file changed on disk after the draft was opened; saving will conflict')}
  const tables = draft.blocks.filter((b) => b.kind === 'table').length
  if (tables > 0) {warnings.push(`${tables} table block(s) are read-only in this version`)}
  const guarded = draft.blocks.filter((b) => b.guarded).length
  if (guarded > 0) {warnings.push(`${guarded} block(s) contain hyperlinks or images and refuse text replacement`)}
  return { ...contextView(abs, draft), warnings }
}

async function toolSave(args) {
  const { draft, abs } = await openDraft(args.path)
  if (!Number.isInteger(args.expectedRevision) || args.expectedRevision !== draft.revision) {
    throw new ToolError(`expectedRevision ${args.expectedRevision} does not match draft revision ${draft.revision}`)
  }
  if (draft.stale) {
    throw new ToolError('conflict: the file changed on disk after the draft was opened; nothing was saved')
  }
  if (draft.pendingOps === 0) {return { path: abs, saved: false, noop: true, revision: draft.revision }}
  const current = await sha256(abs)
  if (current !== draft.baseDigest) {
    draft.stale = true
    throw new ToolError('conflict: the file changed on disk after the draft was opened; nothing was saved')
  }
  const tmp = `${abs  }.orca-tmp.docx`
  try {
    await runEngine({ action: 'save', path: abs, tmp, ops: draft.ops })
    const tmpDigest = await sha256(tmp)
    if ((await sha256(abs)) !== draft.baseDigest) {
      throw new ToolError('conflict: the file changed on disk while saving; nothing was saved')
    }
    await renameWithRetry(tmp, abs)
    const written = await sha256(abs)
    if (written !== tmpDigest) {throw new ToolError('saved file digest mismatch after replace')}
    const opsSaved = draft.pendingOps
    draft.baseDigest = written
    draft.ops = []
    draft.pendingOps = 0
    draft.lastOperationId = null
    for (const block of draft.blocks) {
      delete block.edited
      delete block.inserted
    }
    return { path: abs, saved: true, ops: opsSaved, digest: written.slice(0, 12), revision: draft.revision }
  } finally {
    await rm(tmp, { force: true }).catch(() => {})
  }
}

async function renameWithRetry(from, to) {
  for (let attempt = 0; ; attempt += 1) {
    try {
      await rename(from, to)
      return
    } catch (e) {
      if (attempt >= 5 || !['EBUSY', 'EPERM', 'EACCES'].includes(e.code)) {
        throw new ToolError(
          e.code === 'EBUSY' || e.code === 'EPERM'
            ? `the file is locked (open in Word or an antivirus scan?): ${e.message}`
            : `cannot replace file: ${e.message}`
        )
      }
      await new Promise((r) => setTimeout(r, 150 * (attempt + 1)))
    }
  }
}

function contextView(abs, draft) {
  return {
    path: abs,
    engine: ENGINE_COMMAND.engine,
    revision: draft.revision,
    pendingOps: draft.pendingOps,
    saved: draft.pendingOps === 0 && !draft.stale,
    stale: draft.stale,
    blockCount: draft.blocks.length,
    tableCount: draft.blocks.filter((b) => b.kind === 'table').length,
    guardedBlocks: draft.blocks.filter((b) => b.guarded).length
  }
}

function rejectUnknown(args, allowed) {
  for (const key of Object.keys(args)) {
    if (!allowed.includes(key)) {throw new ToolError(`unknown field: ${key}`)}
  }
}

const HANDLERS = {
  word_read_context: async (args) => {
    rejectUnknown(args, ['path', 'discardPendingEdits'])
    return toolReadContext(args)
  },
  word_read_blocks: async (args) => {
    rejectUnknown(args, ['path', 'start', 'end'])
    return toolReadBlocks(args)
  },
  word_apply_ops: async (args) => {
    rejectUnknown(args, ['path', 'expectedRevision', 'operationId', 'ops'])
    return toolApplyOps(args)
  },
  word_check: async (args) => {
    rejectUnknown(args, ['path'])
    return toolCheck(args)
  },
  word_save: async (args) => {
    rejectUnknown(args, ['path', 'expectedRevision'])
    return toolSave(args)
  }
}

function textResult(value, isError = false) {
  return { content: [{ type: 'text', text: JSON.stringify(value, null, 2) }], isError }
}

async function handleMessage(message) {
  if (!message || message.jsonrpc !== '2.0') {return null}
  const isRequest = message.id !== undefined && message.id !== null
  try {
    if (message.method === 'initialize') {
      const requested = message.params?.protocolVersion
      const protocolVersion = MCP_VERSIONS.includes(requested) ? requested : MCP_VERSION_DEFAULT
      return {
        jsonrpc: '2.0',
        id: message.id,
        result: {
          protocolVersion,
          capabilities: { tools: { listChanged: false } },
          serverInfo: { name: 'office-word', title: 'Word Editor (MCP)', version: SERVER_VERSION }
        }
      }
    }
    if (message.method === 'ping') {return { jsonrpc: '2.0', id: message.id, result: {} }}
    if (message.method === 'tools/list') {
      return { jsonrpc: '2.0', id: message.id, result: { tools: TOOLS } }
    }
    if (message.method === 'tools/call') {
      const name = message.params?.name
      const handler = HANDLERS[name]
      if (!handler) {
        return isRequest
          ? { jsonrpc: '2.0', id: message.id, error: { code: -32602, message: `unknown tool: ${name}` } }
          : null
      }
      try {
        const result = await handler(message.params?.arguments ?? {})
        return { jsonrpc: '2.0', id: message.id, result: textResult(result) }
      } catch (error) {
        const text = error instanceof ToolError ? error.message : `internal error: ${error.message}`
        return { jsonrpc: '2.0', id: message.id, result: textResult({ error: text }, true) }
      }
    }
    return null
  } catch (error) {
    if (!isRequest) {return null}
    return {
      jsonrpc: '2.0',
      id: message.id,
      error: { code: -32603, message: error instanceof Error ? error.message : String(error) }
    }
  }
}

const stdin = createInterface({ input: process.stdin, terminal: false })
let chain = Promise.resolve()
stdin.on('line', (line) => {
  const trimmed = line.trim()
  if (trimmed === '') {return}
  let message
  try {
    message = JSON.parse(trimmed)
  } catch {
    process.stderr.write('office-word: ignoring non-JSON line\n')
    return
  }
  chain = chain
    .then(() => handleMessage(message))
    .then((response) => {
      if (response) {process.stdout.write(`${JSON.stringify(response)}\n`)}
    })
    .catch((error) => {
      process.stderr.write(`office-word: handler crash: ${error?.message ?? error}\n`)
    })
})
stdin.on('close', () => {
  chain.finally(() => process.exit(0))
})
