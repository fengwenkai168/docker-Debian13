#!/usr/bin/env bash
# Playwright MCP 统一启动包装脚本。
#
# 所有 AI 工具共用同一份 @playwright/mcp 和同一份 Chromium：
# - 容器没有显示器，始终使用无界面模式；
# - 容器以 root 运行，关闭 Chromium sandbox；
# - 每次使用独立临时会话，避免多个 AI 工具争抢同一个浏览器配置；
# - 直接使用镜像中已有的 Playwright Chromium，不再额外下载浏览器；
# - 自动生成的文件放在 /tmp，避免在项目目录里留下 .playwright-mcp 目录。

set -Eeuo pipefail

mkdir -p /tmp/playwright-mcp-output

exec /opt/playwright-mcp/node_modules/.bin/playwright-mcp \
    --headless \
    --no-sandbox \
    --isolated \
    --executable-path /usr/local/bin/playwright-chromium \
    --output-dir /tmp/playwright-mcp-output \
    "$@"
