'use strict';
// Standard MCP stdio server. IPC stays inside the user's editor script directory.
const fs = require('node:fs/promises');
const path = require('node:path');
const crypto = require('node:crypto');
const readline = require('node:readline');
const directory = path.resolve(process.argv[2] || '');
const wait = ms => new Promise(resolve => setTimeout(resolve, ms));
const coordinate = { type: 'integer', minimum: 0, maximum: 65535 };
const position = { type: 'object', properties: { x: coordinate, y: coordinate, z: { type: 'integer', minimum: 0, maximum: 15 } }, required: ['x', 'y', 'z'], additionalProperties: false };
const object = properties => ({ type: 'object', properties, additionalProperties: false });
const tools = [
  ['rme_status', 'Inspect the approved working map and connector.', object({}), true],
  ['rme_camera', 'Move the editor camera on the map copy.', position, false],
  ['rme_find_items', 'Find real item IDs by name in loaded Rookhaven data.', object({ query: { type: 'string' }, limit: { type: 'integer', minimum: 1, maximum: 100 } }), true],
  ['rme_list_brushes', 'List loaded terrain/wall brush names.', object({ query: { type: 'string' } }), true],
  ['rme_read_tiles', 'Read map tiles without editing them.', { ...object({ positions: { type: 'array', maxItems: 256, items: position } }), required: ['positions'] }, true],
  ['rme_scan_area', 'Read ground, native collision, item stacks and protected tiles in a bounded rectangle.', { ...object({ minX: coordinate, maxX: coordinate, minY: coordinate, maxY: coordinate, z: { type: 'integer', minimum: 0, maximum: 15 } }), required: ['minX','maxX','minY','maxY','z'] }, true],
  ['rme_edit_tiles', 'Apply one undoable edit inside the approved rectangle. Does not save files.', { ...object({ label: { type: 'string', maxLength: 120 }, borders: { type: 'boolean' }, tiles: { type: 'array', minItems: 1, maxItems: 4096, items: { ...position, properties: { ...position.properties, ground: { type: 'integer', minimum: 1 }, brush: { type: 'string' }, items: { type: 'array', maxItems: 12, items: { type: 'integer', minimum: 1 } }, clearItems: { type: 'boolean' }, wallize: { type: 'boolean' }, removeItems: { type: 'array', maxItems: 12, items: { type: 'integer', minimum: 1 } }, removeCreature: { type: 'string', maxLength: 80 }, removeSpawn: { type: 'boolean' }, creature: { type: 'string', maxLength: 80 }, spawnTime: { type: 'integer', minimum: 10, maximum: 3600 }, spawnRadius: { type: 'integer', minimum: 1, maximum: 10 } } } } }), required: ['tiles'] }, false],
  ['rme_stop', 'Stop the editor connector after finishing an editing session.', object({}), false],
  ['rme_move_items', 'Move explicitly identified chest/teleport objects natively, retaining metadata, within the approved copy.', { ...object({ label: { type: 'string' }, dryRun: { type: 'boolean' }, moves: { type: 'array', minItems: 1, maxItems: 16, items: { ...object({ from: position, to: position, itemId: { type: 'integer', enum: [1740, 1387] }, uniqueId: { type: 'integer', minimum: 0 }, actionId: { type: 'integer', minimum: 0 } }), required: ['from','to','itemId','uniqueId','actionId'] } } }), required: ['moves'] }, false],
].map(([name, description, inputSchema, readOnlyHint]) => ({ name, description, inputSchema, annotations: { readOnlyHint, destructiveHint: false, openWorldHint: false } }));
async function read(name) { try { return JSON.parse(await fs.readFile(path.join(directory, name), 'utf8')); } catch { return null; } }
async function invoke(name, args) {
  const status = await read('status.json');
  if (!status?.connected || Date.now() / 1000 - status.updated > 5) throw new Error('Open the working copy in RME and run Rookhaven MCP connector (Ctrl+Alt+M).');
  const id = crypto.randomUUID();
  const lock = path.join(directory, 'request.lock');
  await fs.mkdir(lock); // Deliberately refuse concurrent independent MCP clients.
  try {
    const request = JSON.stringify({ id, name, arguments: args, expires: Math.floor(Date.now() / 1000) + 20 });
    if (Buffer.byteLength(request) > 1024 * 1024) throw new Error('Request exceeds 1 MiB');
    const temporary = path.join(directory, `request-${id}.tmp`);
    await fs.writeFile(temporary, request, { flag: 'wx' });
    await fs.rename(temporary, path.join(directory, 'request.json'));
    const deadline = Date.now() + 22000;
    while (Date.now() < deadline) {
      const response = await read('response.json');
      if (response?.id === id) {
        if (!response.ok) throw new Error(response.error || 'Editor refused the request');
        return response.result;
      }
      await wait(30);
    }
    throw new Error('Editor response timed out; inspect the map before retrying the edit.');
  } finally { await fs.rmdir(lock); }
}
async function dispatch(request) {
  if (!request || typeof request !== 'object' || request.jsonrpc !== '2.0' || typeof request.method !== 'string') {
    return { jsonrpc: '2.0', id: null, error: { code: -32600, message: 'Invalid request' } };
  }
  if (request.id === undefined) return;
  const result = value => ({ jsonrpc: '2.0', id: request.id, result: value });
  if (request.method === 'initialize') return result({ protocolVersion: '2024-11-05', capabilities: { tools: {} }, serverInfo: { name: 'rookhaven-rme-redux', version: '0.1.0' } });
  if (request.method === 'ping') return result({});
  if (request.method === 'tools/list') return result({ tools });
  if (request.method === 'tools/call') {
    const tool = tools.find(tool => tool.name === request.params?.name);
    if (!tool) return { jsonrpc: '2.0', id: request.id, error: { code: -32602, message: 'Unknown tool' } };
    try { return result({ content: [{ type: 'text', text: JSON.stringify(await invoke(tool.name, request.params.arguments || {})) }] }); }
    catch (error) { return result({ isError: true, content: [{ type: 'text', text: error.message }] }); }
  }
  return { jsonrpc: '2.0', id: request.id, error: { code: -32601, message: 'Method not found' } };
}
let pending = Promise.resolve();
readline.createInterface({ input: process.stdin, terminal: false }).on('line', line => {
  pending = pending.then(async () => {
    let request;
    try { request = JSON.parse(line); } catch { process.stdout.write(JSON.stringify({ jsonrpc: '2.0', id: null, error: { code: -32700, message: 'Invalid JSON' } }) + '\n'); return; }
    const response = await dispatch(request);
    if (response) process.stdout.write(JSON.stringify(response) + '\n');
  }).catch(error => process.stderr.write(error.message + '\n'));
});
