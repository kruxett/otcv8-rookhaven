'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { spawn } = require('node:child_process');
const readline = require('node:readline');
const path = require('node:path');
const fs = require('node:fs/promises');
const os = require('node:os');

test('MCP handshake, tool discovery, malformed input and disconnected editor', async () => {
  const folder = await fs.mkdtemp(path.join(os.tmpdir(), 'rme-mcp-test-'));
  const child = spawn(process.execPath, [path.join(__dirname, 'bridge.cjs'), folder], { stdio: ['pipe', 'pipe', 'pipe'] });
  const lines = readline.createInterface({ input: child.stdout })[Symbol.asyncIterator]();
  async function call(value) { child.stdin.write(JSON.stringify(value) + '\n'); return JSON.parse((await lines.next()).value); }
  try {
    const hello = await call({ jsonrpc: '2.0', id: 1, method: 'initialize', params: { protocolVersion: '2024-11-05' } });
    assert.equal(hello.result.serverInfo.name, 'rookhaven-rme-redux');
    child.stdin.write(JSON.stringify({ jsonrpc: '2.0', method: 'notifications/initialized' }) + '\n');
    const list = await call({ jsonrpc: '2.0', id: 2, method: 'tools/list' });
    assert.equal(list.id, 2);
    assert.equal(list.result.tools.length, 9);
    assert(list.result.tools.some(tool => tool.name === 'rme_scan_area' && tool.annotations.readOnlyHint));
    assert(list.result.tools.some(tool => tool.name === 'rme_edit_tiles' && tool.inputSchema.properties.tiles.maxItems === 4096));
    const status = await call({ jsonrpc: '2.0', id: 3, method: 'tools/call', params: { name: 'rme_status', arguments: {} } });
    assert.equal(status.result.isError, true);
    assert.match(status.result.content[0].text, /Open the working copy/);
    assert.equal((await call(null)).error.code, -32600);
    child.stdin.write('broken json\n');
    assert.equal(JSON.parse((await lines.next()).value).error.code, -32700);
    assert.deepEqual(await fs.readdir(folder), []);
  } finally { child.kill(); await fs.rm(folder, { recursive: true }); }
});
