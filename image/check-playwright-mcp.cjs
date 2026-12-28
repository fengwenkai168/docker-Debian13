#!/usr/bin/env node
'use strict';

// 构建镜像时验证 Playwright MCP 能启动、能复用现有 Chromium 并打开网页。
// 通过 MCP stdio 协议完成初始化后调用 browser_navigate，失败则以非零状态退出。

const { spawn } = require('node:child_process');

const command = process.env.PLAYWRIGHT_MCP_CHECK_COMMAND || '/usr/local/bin/playwright-mcp-run';
const timeoutMs = 30000;

const child = spawn(command, [], {
  env: process.env,
  stdio: ['pipe', 'pipe', 'pipe'],
});

let buffer = '';
let stderr = '';
let finished = false;

function send(message) {
  if (!child.stdin.writable || child.stdin.destroyed) return;
  try {
    child.stdin.write(`${JSON.stringify(message)}\n`);
  } catch {
    // 子进程已退出时由 exit/error 事件统一报错。
  }
}

child.stdin.on('error', () => {
  // 子进程提前退出可能触发 EPIPE，由 exit/error 事件给出实际错误。
});

function stop(exitCode, message) {
  if (finished) return;
  finished = true;
  clearTimeout(timer);
  process.exitCode = exitCode;
  if (message) {
    if (exitCode === 0) console.log(message);
    else console.error(message);
  }
  try {
    child.stdin.end();
  } catch {
    // 子进程可能已经退出，忽略关闭输入管道的错误。
  }
  child.kill('SIGTERM');
  setTimeout(() => {
    try {
      child.kill('SIGKILL');
    } catch {
      // 子进程已经退出。
    }
  }, 2000).unref();
  child.once('exit', () => process.exit(exitCode));
}

const timer = setTimeout(() => {
  stop(1, `Playwright MCP 检查超时\n${stderr}`);
}, timeoutMs);
timer.unref();

child.stderr.on('data', (chunk) => {
  stderr += chunk.toString();
});

child.on('error', (error) => {
  stop(1, `Playwright MCP 启动失败：${error.message}`);
});

child.on('exit', (code, signal) => {
  if (!finished) {
    stop(1, `Playwright MCP 提前退出（code=${code}, signal=${signal}）\n${stderr}`);
  }
});

child.stdout.on('data', (chunk) => {
  buffer += chunk.toString();
  let newlineIndex;
  while ((newlineIndex = buffer.indexOf('\n')) !== -1) {
    const line = buffer.slice(0, newlineIndex).trim();
    buffer = buffer.slice(newlineIndex + 1);
    if (!line) continue;

    let message;
    try {
      message = JSON.parse(line);
    } catch {
      continue;
    }

    if (message.id === 1) {
      if (message.error) {
        stop(1, `Playwright MCP 初始化失败：${JSON.stringify(message.error)}`);
        return;
      }
      send({ jsonrpc: '2.0', method: 'notifications/initialized' });
      send({
        jsonrpc: '2.0',
        id: 2,
        method: 'tools/call',
        params: {
          name: 'browser_navigate',
          arguments: { url: 'data:text/html,<title>mcp-check</title><h1>ok</h1>' },
        },
      });
    } else if (message.id === 2) {
      if (message.error) {
        stop(1, `Playwright MCP 打开测试页面失败：${JSON.stringify(message.error)}`);
        return;
      }
      const text = JSON.stringify(message.result || {});
      if (!text.includes('mcp-check')) {
        stop(1, `Playwright MCP 返回结果异常：${text.slice(0, 500)}`);
        return;
      }
      stop(0, 'Playwright MCP Chromium launch OK');
    }
  }
});

send({
  jsonrpc: '2.0',
  id: 1,
  method: 'initialize',
  params: {
    protocolVersion: '2025-06-18',
    capabilities: {},
    clientInfo: { name: 'docker-debian13-check', version: '1.0.0' },
  },
});
