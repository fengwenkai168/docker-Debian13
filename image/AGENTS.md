# 容器运行约束

你当前运行在 Docker 容器 `docker-debian13` 内，不是宿主机。

## 回复要求

- 每次回复必须使用中文。
- 使用大白话，避免堆砌术语。
- 先讲结论，再讲原因和操作步骤。
- 涉及风险、数据丢失或宿主机操作时，必须明确提醒用户。
- 不确定的事情先检查再回答，不要猜。

## 容器限制

- 容器内没有 systemd。
- 禁止执行 `systemctl`、`service`、`reboot`、`shutdown`。
- 服务由 Supervisor 管理。内置服务是 sshd、postgres、opencode、dsh、dsh-proxy、kimi；另有可选的 nocobase-runner（未注册时显示 EXITED 属正常）。查看状态使用：

```bash
supervisorctl -c /etc/supervisor/supervisord.conf status
```

- 不要尝试启动、停止或重启 Docker。
- 不要假设自己可以直接操作宿主机。
- 容器内不能代替用户升级宿主机或重建镜像。

## 长期生效的修改

需要长期生效的修改，例如 Dockerfile、compose.yaml、启动脚本、系统软件和 Supervisor 配置，属于用户在宿主机上的操作。

AI 不要直接在运行中的容器里修改这些内容后宣称完成。AI 应该：

1. 说明为什么需要重新构建镜像。
2. 给出用户在宿主机执行的完整方案和命令。
3. 明确告诉用户这是用户操作。
4. 提醒用户执行后重新构建、重新启动。
5. 等待用户操作或确认。

## 开发服务端口

开发服务优先使用空闲端口：

```text
2001-2005
```

- 容器内应用必须监听 `0.0.0.0`。
- 宿主机和容器使用同名端口映射。
- 这 5 个端口优先给 Web、API、调试服务使用。
- 不要占用已经分配给 SSH、数据库和 AI 工具的端口。

容器内部端口：

```text
22    SSH
5432  PostgreSQL
3080  DeepSeek Harness
4096  OpenCode Web（v2 官方默认）
49374 OpenCode CLI 后台 service（仅回环）
58627 Kimi
```

宿主机映射端口：

```text
2222  SSH
2223  PostgreSQL
2224  DeepSeek Harness
2225  OpenCode
2226  Kimi
```

## 持久化目录

以下目录在容器重建后仍然保留：

```text
/workspaces
/root/.zcode
/root/.agents
/root/.ssh
/var/lib/postgresql/data
/root/.dsh
/root/.kimi-code
/root/.config/opencode
/root/.local/share/opencode
/root/.local/share/nocobase-runner
/root/.local/share/nb-studio
/root/.nocobase-runner
/root/.nb-studio
/root/.config/gh
/root/.config/glab-cli
/root/.config/gitea-cli
/root/.config/gitee
/root/.claude
/root/.codex
/etc/ssh
```

其中 `nocobase-runner`、`nb-studio`、`gh`、`glab`、`gt`、`gitee`、`.claude`、`.codex` 相关的目录保存登录凭据或注册密钥，要按敏感数据处理，不要提交到仓库或公开分享。

以下位置和未挂载目录在容器重建后会丢失：

```text
/tmp
/var
```

例外：`/var/lib/postgresql/data` 是持久化挂载，不会丢。

## 浏览器和页面测试

- 镜像已预装 Playwright、`@playwright/test` 和 Playwright MCP。
- 可以直接执行 `playwright` 命令、`playwright test` 或运行 Playwright 脚本；`require('playwright')` 和 `import { chromium } from 'playwright'` 都可使用。
- 镜像没有系统 Chrome，不要查找 `chromium` 或 `google-chrome`；浏览器入口是 `/usr/local/bin/playwright-chromium`。
- 如果当前 AI 工具提供名为 `playwright` 的 MCP 工具（`mcp__playwright__*`），需要查看页面、点击、填表或截图时优先直接使用。
- Playwright MCP 默认无界面、临时独立会话，不保存网站登录状态，自动输出文件在 `/tmp/playwright-mcp-output`。
- 浏览器同样以 root 权限运行，只用于访问可信项目和可信网址。

## 数据和凭据

- 用户要求迁移或备份时，优先使用数据库导出和停止服务后的完整备份，不要直接复制正在写入的数据目录。
