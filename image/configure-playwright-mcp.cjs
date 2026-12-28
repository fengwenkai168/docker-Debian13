#!/usr/bin/env node
'use strict';

// 容器启动时把 Playwright MCP 补进各 AI 工具的持久化配置。
// 原则：只在缺少 playwright 这一项时添加，已有配置和自定义项一律不覆盖。
// 任何单个配置读取或写入失败都只打印警告，不阻塞容器启动。

const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

const MCP_COMMAND = '/usr/local/bin/playwright-mcp-run';

function log(message) {
  console.log(`[playwright-mcp] ${message}`);
}

function warn(message) {
  console.warn(`[playwright-mcp] 警告：${message}`);
}

function readJsonFile(file) {
  if (!fs.existsSync(file)) return {};
  const text = fs.readFileSync(file, 'utf8');
  if (!text.trim()) return {};
  const data = JSON.parse(text);
  if (data === null || typeof data !== 'object' || Array.isArray(data)) {
    throw new Error('顶层必须是 JSON 对象');
  }
  return data;
}

function writeFilePreservingMode(file, content) {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  if (!fs.existsSync(file)) {
    fs.writeFileSync(file, content, { mode: 0o600 });
  } else {
    fs.writeFileSync(file, content);
  }
}

function writeJsonFile(file, data) {
  writeFilePreservingMode(file, `${JSON.stringify(data, null, 2)}\n`);
}

function ensureObject(parent, key) {
  const value = parent[key];
  if (value === null || typeof value !== 'object' || Array.isArray(value)) {
    parent[key] = {};
  }
  return parent[key];
}

function configureOpenCode() {
  const configDir = process.env.XDG_CONFIG_HOME
    ? path.join(process.env.XDG_CONFIG_HOME, 'opencode')
    : path.join(os.homedir(), '.config', 'opencode');
  const file = path.join(configDir, 'opencode.json');
  const data = readJsonFile(file);
  const mcp = ensureObject(data, 'mcp');
  const servers = ensureObject(mcp, 'servers');
  if (
    Object.prototype.hasOwnProperty.call(mcp, 'playwright')
    || Object.prototype.hasOwnProperty.call(servers, 'playwright')
  ) {
    return false;
  }
  servers.playwright = {
    type: 'local',
    command: [MCP_COMMAND],
  };
  writeJsonFile(file, data);
  log(`已为 OpenCode 添加 Playwright MCP：${file}`);
  return true;
}

function configureClaudeCode() {
  const configDir = process.env.CLAUDE_CONFIG_DIR || path.join(os.homedir(), '.claude');
  const file = path.join(configDir, '.claude.json');
  const data = readJsonFile(file);
  const servers = ensureObject(data, 'mcpServers');
  if (Object.prototype.hasOwnProperty.call(servers, 'playwright')) {
    return false;
  }
  servers.playwright = {
    type: 'stdio',
    command: MCP_COMMAND,
    args: [],
    env: {},
  };
  writeJsonFile(file, data);
  log(`已为 Claude Code 添加 Playwright MCP：${file}`);
  return true;
}

function configureKimiCode() {
  const configDir = process.env.KIMI_CODE_HOME || path.join(os.homedir(), '.kimi-code');
  const file = path.join(configDir, 'mcp.json');
  const data = readJsonFile(file);
  const servers = ensureObject(data, 'mcpServers');
  if (Object.prototype.hasOwnProperty.call(servers, 'playwright')) {
    return false;
  }
  servers.playwright = {
    command: MCP_COMMAND,
    args: [],
  };
  writeJsonFile(file, data);
  log(`已为 Kimi Code 添加 Playwright MCP：${file}`);
  return true;
}

function configureCodex() {
  const configDir = process.env.CODEX_HOME || path.join(os.homedir(), '.codex');
  const file = path.join(configDir, 'config.toml');
  const existing = fs.existsSync(file) ? fs.readFileSync(file, 'utf8') : '';
  if (/^\s*\[\s*mcp_servers\.playwright\s*\]\s*$/m.test(existing)) {
    return false;
  }
  const block = [
    '[mcp_servers.playwright]',
    `command = ${JSON.stringify(MCP_COMMAND)}`,
    'args = []',
    '',
  ].join('\n');
  const separator = existing.length === 0 ? '' : existing.endsWith('\n') ? '\n' : '\n\n';
  writeFilePreservingMode(file, `${existing}${separator}${block}`);
  log(`已为 Codex CLI 添加 Playwright MCP：${file}`);
  return true;
}

const configurators = [
  ['OpenCode', configureOpenCode],
  ['Claude Code', configureClaudeCode],
  ['Kimi Code', configureKimiCode],
  ['Codex CLI', configureCodex],
];

for (const [name, configure] of configurators) {
  try {
    configure();
  } catch (error) {
    warn(`${name} 配置未修改：${error instanceof Error ? error.message : String(error)}`);
  }
}
