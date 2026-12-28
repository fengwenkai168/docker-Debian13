# 使用 Node.js 官方镜像作为基础镜像。
# NODE_VERSION=24 使用浮动的 node:24-trixie 标签，每次无缓存构建都会
# 获取 Node.js 24 系列当时的最新补丁版本，而不是固定在某个旧版本。
# trixie 是 Debian 13 的发行版代号。
# compose.yaml 同时开启 build.pull，确保每次构建先检查并拉取最新基础镜像。
ARG NODE_VERSION=24
FROM node:${NODE_VERSION}-trixie

# ARG 定义“构建时参数”，可以在 docker compose 的 build.args 中覆盖。
# 它们主要用于构建镜像，不等同于容器运行时的 environment 环境变量。

# Node 官方镜像自带一个 npm 版本，但不一定是 npm 11 的最新补丁版本。
# 这里安装 npm@11，每次全新构建都会解析 npm 11 系列当时的最新版本。
ARG NPM_VERSION=11

# 让 apt 安装软件时不弹出交互式配置界面，避免自动构建卡住。
# 这里使用 ARG，因此不会把 DEBIAN_FRONTEND 永久保留为容器运行环境变量。
ARG DEBIAN_FRONTEND=noninteractive

# Debian apt 镜像主机名。
# 本地构建默认使用阿里云；GitHub Actions 会通过构建参数改为 deb.debian.org，
# 避免海外 Runner 访问国内镜像速度过慢。
ARG APT_MIRROR=mirrors.aliyun.com

# 要求 pnpm 不低于 11.11，同时固定在主版本 11，不跨到 pnpm 12。
# ^11.11.0 会在每次全新构建时解析为 11.x 系列当时的最新版本。
# 当前 npm 上 pnpm 11 的最新版本是 11.29.0，满足大于 11.11 的要求。
ARG PNPM_VERSION=^11.11.0

# OpenCode 固定主版本 2，每次全新构建获取 OpenCode v2 系列的最新版本。
ARG OPENCODE_VERSION=2

# 安装 npm latest 标签对应的 DeepSeek Harness 最新稳定版。
# npm 包名为 @deepseek-ai/dsh，安装后提供 dsh 命令。
# 如果上游发布新的 latest，下一次无缓存构建会自动升级。
ARG DSH_VERSION=latest

# 安装 npm latest 标签对应的 Kimi Code CLI 最新稳定版。
# npm 包名为 @moonshot-ai/kimi-code，安装后提供 kimi 命令。
# 如果上游发布新的 latest，下一次无缓存构建会自动升级。
ARG KIMI_CODE_VERSION=latest

# 安装 npm latest 标签对应的 Claude Code 和 Codex CLI 最新稳定版。
# npm 包名分别为 @anthropic-ai/claude-code 和 @openai/codex，
# 安装后分别提供 claude 和 codex 命令。
# 两个包都自带对应平台的原生二进制，linux/amd64 和 linux/arm64 均可使用。
ARG CLAUDE_CODE_VERSION=latest
ARG CODEX_VERSION=latest

# Playwright npm 包版本。latest 会在每次全新构建时解析当前最新稳定版。
# Playwright 与它下载的 Chromium 浏览器版本必须匹配，因此由同一构建步骤安装。
ARG PLAYWRIGHT_VERSION=latest

# Playwright MCP 服务版本。latest 会在每次全新构建时解析当前最新稳定版。
# MCP 使用独立目录安装，并复用上面安装的 Playwright Chromium，避免重复下载浏览器。
ARG PLAYWRIGHT_MCP_VERSION=latest

# GitLab / Gitea / Gitee 官方 CLI 版本。
# latest 表示构建时通过官方发布信息解析当前最新稳定版；
# 需要固定版本时可用 --build-arg 覆盖，例如 GLAB_VERSION=1.133.0。
ARG GLAB_VERSION=latest
ARG GITEA_CLI_VERSION=latest
ARG GITEE_CLI_VERSION=latest

# 在同一个 RUN 中完成系统软件安装、Node.js 全局工具安装和缓存清理。
# 这样可以避免 apt/npm 缓存被前面的镜像层保留下来，减小最终镜像体积。
RUN if [ -n "${APT_MIRROR}" ] && [ "${APT_MIRROR}" != "deb.debian.org" ]; then \
        sed -i "s/deb.debian.org/${APT_MIRROR}/g; s/security.debian.org/${APT_MIRROR}/g" \
            /etc/apt/sources.list.d/debian.sources; \
    fi \
    # 本地默认把 Debian 源替换为阿里云；GitHub Actions 保持 deb.debian.org。
    # 下面的 apt-get update 用于刷新软件包索引。
    && apt-get update \
    # -y：自动确认安装。
    # --no-install-recommends：只安装必要依赖，不安装推荐的额外软件。
    # 以下系统工具均使用 Debian 13 软件源中的最新可用版本。
    # Debian 稳定源可能落后于各个项目的上游最新版本，但经过发行版测试，
    # 与当前基础系统兼容，构建稳定且不需要在镜像中编译源码。
    && apt-get install -y --no-install-recommends \
        # 容器启动脚本使用的 Shell。
        bash \
        # HTTPS 证书，供下载软件包及访问 HTTPS 服务时使用。
        ca-certificates \
        # HTTP 客户端；也供 Compose 健康检查请求 OpenCode 的 /api/info 接口。
        curl \
        # 项目开发所需的 Git 版本控制工具。
        git \
        # 命令行 JSON 处理器，提供 jq 命令。
        jq \
        # 提供 sshd，允许通过宿主机的 2222 端口 SSH 登录容器。
        openssh-server \
        # 多线程 gzip 实现，提供 pigz 命令，适合压缩大文件。
        pigz \
        # 高速递归文本搜索工具，提供 rg 命令。
        ripgrep \
        # 本地/远程文件同步和增量复制工具。
        rsync \
        # 同时管理 sshd、OpenCode、DeepSeek Harness、dsh Web 代理和 Kimi Web，
        # 并负责异常重启和日志转发。
        supervisor \
        # 7-Zip 压缩/解压工具；Debian 13 的 7zip 包提供 7z、7za、7zr 命令。
        # 注意：受许可证影响，默认包不包含 RAR 解压支持。
        7zip \
    # 先把基础镜像自带的 npm 升级到 npm 11 系列的最新版本。
    # 后面的 pnpm、OpenCode、DSH、Kimi、Claude Code 和 Codex 都使用升级后的 npm 安装。
    && npm install --global "npm@${NPM_VERSION}" \
    # 在构建日志中明确显示最终 Node.js 和 npm 版本，
    # 便于确认没有因为基础镜像缓存而使用旧版本。
    && node --version \
    && npm --version \
    # 全局安装 pnpm 11、OpenCode v2 以及 DSH/Kimi/Claude Code/Codex 的 npm latest 版本。
    # 这些工具都安装到 Node.js 全局目录中，由 root 用户直接运行；
    # 本镜像不会创建 dsh、kimi 或其他额外的 Linux 系统用户。
    # OPENCODE_VERSION=2 时，OpenCode 实际安装包为 @opencode/cli@2。
    # OpenCode 的 postinstall 脚本会选择适合当前 CPU/系统的原生二进制文件，
    # Claude Code 的 postinstall 同样会挑选并安装对应平台的原生二进制，
    # 因此安装时不能添加 --ignore-scripts。
    # --allow-scripts 显式允许以下可信包执行安装脚本：
    # - Claude Code/OpenCode/Kimi 的原生二进制选择
    # - DSH 的 spawn helper
    # - koffi/node-pty 的原生模块构建
    # - Google GenAI/protobufjs 的安装钩子
    # 不使用 --dangerously-allow-all-scripts，避免放行未知包。
    # Codex CLI 的 npm 包只是启动器，原生二进制由 optionalDependencies 提供，不需要安装脚本。
    && npm install --global \
        "--allow-scripts=@anthropic-ai/claude-code,@moonshot-ai/kimi-code,@opencode/cli,@deepseek-ai/dsh-subprocess-local,koffi,node-pty,@google/genai,protobufjs" \
        "pnpm@${PNPM_VERSION}" \
        "@opencode/cli@${OPENCODE_VERSION}" \
        "@deepseek-ai/dsh@${DSH_VERSION}" \
        "@moonshot-ai/kimi-code@${KIMI_CODE_VERSION}" \
        "@anthropic-ai/claude-code@${CLAUDE_CODE_VERSION}" \
        "@openai/codex@${CODEX_VERSION}" \
    # 输出 pnpm 实际安装版本，确认获取到 pnpm 11 系列的最新版本。
    # 校验主版本必须为 11，次版本必须不小于 11，防止依赖解析异常时
    # 安装成 pnpm 12 或低于 11.11 的旧版本。
    && pnpm --version \
    && test "$(pnpm --version | cut -d. -f1)" = "11" \
    && test "$(pnpm --version | cut -d. -f2)" -ge 11 \
    # 在构建阶段验证 OpenCode 命令可以运行，并将版本显示在构建日志中。
    # 如果二进制文件安装失败，镜像构建会在这里直接失败。
    && opencode --version \
    # 验证 DeepSeek Harness 的 dsh 命令可以运行。
    # dsh 要求 Node.js >= 24.9.0；node:24-trixie 当前满足该要求。
    && dsh --version \
    # 验证 Kimi Code CLI 的 kimi 命令可以运行。
    # Kimi 当前要求 Node.js >= 22.19.0；Node 24 满足要求。
    # 由于使用 npm latest，上游未来提高 Node 版本要求时可能需要升级基础镜像。
    && kimi --version \
    # 验证 Claude Code 的 claude 命令可以运行。
    # 该命令由 postinstall 安装的原生二进制提供；
    # 如果 --allow-scripts 漏配，构建会在这里直接失败。
    && claude --version \
    # 验证 Codex CLI 的 codex 命令可以运行。
    # CODEX_HOME 指向临时目录，避免 --version 在镜像里留下临时文件；
    # 目录必须提前创建，且不能位于 /tmp，否则 codex 会打印警告。
    && rm -rf /root/.codex-version-check \
    && mkdir -p /root/.codex-version-check \
    && CODEX_HOME=/root/.codex-version-check codex --version \
    && rm -rf /root/.codex-version-check \
    # 输出新增系统工具的版本，便于在构建日志中确认实际安装结果。
    # 这里不会固定具体小版本，每次构建会获取 Debian 13 软件源当时的最新版本。
    && git --version \
    && rg --version \
    && jq --version \
    && curl --version | head -n 1 \
    && rsync --version | head -n 1 \
    && 7z | head -n 2 \
    && pigz --version \
    # 清理 npm 下载缓存，避免无用文件进入最终镜像。
    && npm cache clean --force \
    # 清理 apt 软件包索引；必须与 apt-get update 位于同一个 RUN 层。
    && rm -rf /var/lib/apt/lists/* \
    # openssh-server 安装时可能自动生成 host key。
    # 删除镜像内的 key，避免使用该镜像的多个容器共用同一 SSH 主机身份。
    # 容器首次启动时，docker-entrypoint.sh 会通过 ssh-keygen -A 重新生成，
    # 并保存在 Compose 挂载的 ./etc/ssh 目录中。
    && rm -f /etc/ssh/ssh_host_* \
    # /run/sshd：sshd 运行所需的目录。
    # /workspaces：默认项目工作目录，同时对应 Compose 的持久化挂载。
    # /root/.claude、/root/.codex：AI CLI 的默认配置目录；
    # Compose 会用持久化目录覆盖，未挂载时也能直接使用。
    && mkdir -p /run/sshd /workspaces /root/.claude /root/.codex

# ============================================================================
# 安装通用开发工具和中文字体
# ============================================================================
# 全部使用 Debian 13 软件源中的最新可用版本。
# 基础 Node 镜像来自 buildpack-deps，已经包含 gcc/g++/make/wget/unzip 等，
# 这里只补充它没有的 Python、网络排障和编辑器工具。
# 系统 Chromium 不在这里安装：AI 浏览器自动化使用后面单独下载的
# Playwright Chromium，避免同时保留两套浏览器、白白增加镜像体积。
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        # 常用 C/C++ 构建工具；gcc/g++/make 已由基础镜像提供。
        cmake \
        # dig、nslookup 等 DNS 查询工具。
        dnsutils \
        # 字体管理工具，提供 fc-list、fc-cache。
        fontconfig \
        # Noto CJK 中文字体（简体、繁体、日文、韩文）。
        fonts-noto-cjk \
        # 彩色 emoji 字体，避免网页 emoji 显示为方框。
        fonts-noto-color-emoji \
        # 处理 GitHub CLI 和 PostgreSQL 官方 apt 源的 GPG key。
        gnupg \
        # 进程和资源查看工具。
        htop \
        # ip、ss 等网络配置/查看工具。
        iproute2 \
        # ping 命令。
        iputils-ping \
        # 日志分页查看器。
        less \
        # 生成 zh_CN.UTF-8 locale，供中文环境和 Playwright 浏览器使用。
        locales \
        # 查看打开的文件和端口。
        lsof \
        # nc 命令，网络连通性测试。
        netcat-openbsd \
        # 查询 pkg-config 管理的编译参数。
        pkg-config \
        # Python 3 解释器和包管理基础。
        python3 \
        # pip 包管理器。
        python3-pip \
        # venv 虚拟环境支持。
        python3-venv \
        # 系统调用跟踪排障。
        strace \
        # 路由追踪。
        traceroute \
        # 提供 runuser 和 setpriv，供 PostgreSQL 以 postgres 用户安全运行。
        util-linux \
        # 终端编辑器。
        vim \
        # zip 压缩；unzip 已由基础镜像提供。
        zip \
    # 只生成简体中文 UTF-8 locale，不生成无关语言以控制镜像体积。
    && sed -i 's/^# *zh_CN\.UTF-8 UTF-8$/zh_CN.UTF-8 UTF-8/' /etc/locale.gen \
    && locale-gen \
    && update-locale LANG=zh_CN.UTF-8 LANGUAGE=zh_CN:zh \
    # Debian 的 pip 通常只提供 pip3，这里补充用户请求的 pip 命令。
    && ln -sf /usr/bin/pip3 /usr/local/bin/pip \
    # 删除 apt 索引，控制镜像体积。
    && rm -rf /var/lib/apt/lists/*

# 默认使用简体中文 locale。
# Playwright Chromium 和其他程序会继承该语言环境，LANGUAGE 为 gettext 提供中文优先级。
ENV LANG=zh_CN.UTF-8 \
    LANGUAGE=zh_CN:zh

# 把用户级命令目录加入 PATH，便于直接执行安装脚本放入的
# nocobase-runner、nb-studio 等命令。登录 shell 会读取 /etc/profile 并重置
# PATH，因此再写一个 profile.d 片段，保证 SSH 登录后也能找到这些命令。
ENV PATH="/root/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

# 把 Claude Code 和 Codex 的配置目录固定到已经挂载的持久化目录。
# Claude Code 默认会把 ~/.claude.json 写在配置目录外面；
# 设置 CLAUDE_CONFIG_DIR 后，账号信息、首次设置和 .claude.json
# 都会写进 /root/.claude，重建容器后不需要重新登录或重新做首次设置。
# Codex 默认使用 ~/.codex，这里显式设置 CODEX_HOME，避免依赖 HOME。
# 同时关闭 Claude Code 自更新，版本由镜像构建统一控制。
ENV CLAUDE_CONFIG_DIR=/root/.claude \
    CODEX_HOME=/root/.codex \
    DISABLE_AUTOUPDATER=1

# SSH 登录会话不会自动继承镜像的 ENV，只读取 PAM 的 /etc/environment
# 和登录 shell 的 /etc/profile.d，因此把上面的变量同时写入这两处。
# profile.d 使用 ${变量:-默认值}，保留运行环境里已有的覆盖值；
# /etc/environment 只支持简单的 KEY=VALUE，写入构建时的默认值。
RUN printf '%s\n' 'export PATH="/root/.local/bin:$PATH"' > /etc/profile.d/00-root-local-bin.sh \
    && printf 'export CLAUDE_CONFIG_DIR="${CLAUDE_CONFIG_DIR:-%s}"\nexport CODEX_HOME="${CODEX_HOME:-%s}"\nexport DISABLE_AUTOUPDATER="${DISABLE_AUTOUPDATER:-%s}"\n' \
        "$CLAUDE_CONFIG_DIR" "$CODEX_HOME" "$DISABLE_AUTOUPDATER" \
        > /etc/profile.d/00-ai-cli.sh \
    && touch /etc/environment \
    && printf '\nCLAUDE_CONFIG_DIR=%s\nCODEX_HOME=%s\nDISABLE_AUTOUPDATER=%s\n' \
        "$CLAUDE_CONFIG_DIR" "$CODEX_HOME" "$DISABLE_AUTOUPDATER" \
        >> /etc/environment

# ============================================================================
# 安装 GitHub CLI 和 PostgreSQL 16
# ============================================================================
# gh 使用 GitHub 官方 apt 源，避免 Debian 自带版本过旧或接口不兼容。
# PostgreSQL 16 使用 PGDG 官方 apt 源，安装服务端和配套客户端。
# PGDG 的 trixie-pgdg 当前提供 PostgreSQL 16.14 系列。
RUN mkdir -p /etc/apt/keyrings \
    # 导入 GitHub CLI 官方签名 key。
    && curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
        -o /etc/apt/keyrings/githubcli-archive-keyring.gpg \
    && chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg \
    # 添加 GitHub CLI 官方 stable 软件源。
    && echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
        > /etc/apt/sources.list.d/github-cli.list \
    # 导入 PostgreSQL 官方 PGDG 签名 key。
    && curl -fsSL https://www.postgresql.org/media/keys/ACCC4CF8.asc \
        | gpg --dearmor -o /usr/share/keyrings/postgresql.gpg \
    && chmod 0644 /usr/share/keyrings/postgresql.gpg \
    # 添加 Debian 13 对应的 trixie-pgdg 软件源。
    && echo "deb [signed-by=/usr/share/keyrings/postgresql.gpg] https://apt.postgresql.org/pub/repos/apt trixie-pgdg main" \
        > /etc/apt/sources.list.d/pgdg.list \
    && apt-get update \
    # postgresql-16 会同时安装服务端、psql、pg_dump、pg_restore 等客户端。
    # 安装时会自动创建用于运行数据库的系统用户 postgres，不能以 root 运行 PostgreSQL。
    && apt-get install -y --no-install-recommends \
        gh \
        postgresql-16 \
    && rm -rf /var/lib/apt/lists/* \
    && command -v gh \
    && command -v psql \
    # PostgreSQL 服务端二进制不加入 PATH，直接检查版本化路径。
    && test -x /usr/lib/postgresql/16/bin/postgres

# ============================================================================
# 安装 GitLab CLI、Gitea CLI 和 Gitee CLI
# ============================================================================
# Debian 13 官方的 glab 仍停留在 1.53.0，gt 和 gitee 则不在官方源中，
# 因此直接从各自官方 Release 下载 .deb 或二进制，并校验 SHA-256。
# 三个工具的发布产物都只区分 amd64 和 arm64；其他架构直接报错。
RUN apt-get update \
    # latest 表示构建时解析官方最新稳定版；显式版本则原样使用。
    # GitHub Runner 有时会被官方 API 临时限流（403），此时回落到已知可用版本，
    # 避免因为某个平台接口临时抽风导致整个镜像构建失败。
    && if [ "${GLAB_VERSION}" = "latest" ]; then \
           GLAB_VERSION="$(curl -fsSL --retry 3 --retry-delay 2 --retry-all-errors --max-time 30 \
               'https://gitlab.com/api/v4/projects/gitlab-org%2Fcli/releases?per_page=1' \
               | jq -r '.[0].tag_name // empty')"; \
           if ! echo "${GLAB_VERSION#v}" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$'; then \
               echo "警告：GitLab API 暂不可用，glab 使用已知版本 1.141.0。" >&2; \
               GLAB_VERSION="1.141.0"; \
           fi; \
       fi \
    && GLAB_VERSION="${GLAB_VERSION#v}" \
    && if [ "${GITEA_CLI_VERSION}" = "latest" ]; then \
           GITEA_CLI_VERSION="$(curl -fsSL --retry 3 --retry-delay 2 --retry-all-errors --max-time 30 \
               'https://dl.gitea.com/gitea-cli/version.json' \
               | jq -r '.latest.version // empty')"; \
           if ! echo "${GITEA_CLI_VERSION#v}" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$'; then \
               echo "警告：Gitea CLI 版本接口暂不可用，gt 使用已知版本 2.3.0。" >&2; \
               GITEA_CLI_VERSION="2.3.0"; \
           fi; \
       fi \
    && GITEA_CLI_VERSION="${GITEA_CLI_VERSION#v}" \
    && if [ "${GITEE_CLI_VERSION}" = "latest" ]; then \
           GITEE_CLI_VERSION="$(curl -fsSL --retry 3 --retry-delay 2 --retry-all-errors --max-time 30 \
               'https://gitee.com/api/v5/repos/oschina/gitee-cli/releases/latest' \
               | jq -r '.tag_name // empty')"; \
           if ! echo "${GITEE_CLI_VERSION#v}" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$'; then \
               echo "警告：Gitee CLI 版本接口暂不可用，gitee 使用已知版本 0.3.4。" >&2; \
               GITEE_CLI_VERSION="0.3.4"; \
           fi; \
       fi \
    && GITEE_CLI_VERSION="${GITEE_CLI_VERSION#v}" \
    # 版本号为空或格式异常时立即失败，避免拼接出错误 URL。
    && for git_cli_version in "${GLAB_VERSION}" "${GITEA_CLI_VERSION}" "${GITEE_CLI_VERSION}"; do \
           echo "${git_cli_version}" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' \
               || { echo "无法解析 Git 平台 CLI 版本：${git_cli_version}" >&2; exit 1; }; \
       done \
    # 三个工具的发布产物都只区分 amd64 和 arm64。
    && case "$(dpkg --print-architecture)" in \
           amd64|arm64) git_cli_arch="$(dpkg --print-architecture)" ;; \
           *) echo "不支持的架构：$(dpkg --print-architecture)" >&2; exit 1 ;; \
       esac \
    && glab_deb="glab_${GLAB_VERSION}_linux_${git_cli_arch}.deb" \
    && gt_deb="gitea-cli_${GITEA_CLI_VERSION}_${git_cli_arch}.deb" \
    && gitee_tar="gitee_${GITEE_CLI_VERSION}_linux_${git_cli_arch}.tar.gz" \
    # 下载三个工具的发布物和各自的 checksums.txt。
    && curl -fsSL --retry 3 --retry-delay 2 --retry-all-errors --max-time 180 -o "/tmp/${glab_deb}" \
        "https://gitlab.com/gitlab-org/cli/-/releases/v${GLAB_VERSION}/downloads/${glab_deb}" \
    && curl -fsSL --retry 3 --retry-delay 2 --retry-all-errors --max-time 180 -o /tmp/glab-checksums.txt \
        "https://gitlab.com/gitlab-org/cli/-/releases/v${GLAB_VERSION}/downloads/checksums.txt" \
    && curl -fsSL --retry 3 --retry-delay 2 --retry-all-errors --max-time 180 -o "/tmp/${gt_deb}" \
        "https://gitea.com/gitea/cli/releases/download/v${GITEA_CLI_VERSION}/${gt_deb}" \
    && curl -fsSL --retry 3 --retry-delay 2 --retry-all-errors --max-time 180 -o /tmp/gt-checksums.txt \
        "https://gitea.com/gitea/cli/releases/download/v${GITEA_CLI_VERSION}/checksums.txt" \
    && curl -fsSL --retry 3 --retry-delay 2 --retry-all-errors --max-time 180 -o "/tmp/${gitee_tar}" \
        "https://gitee.com/oschina/gitee-cli/releases/download/v${GITEE_CLI_VERSION}/${gitee_tar}" \
    && curl -fsSL --retry 3 --retry-delay 2 --retry-all-errors --max-time 180 -o /tmp/gitee-checksums.txt \
        "https://gitee.com/oschina/gitee-cli/releases/download/v${GITEE_CLI_VERSION}/checksums.txt" \
    # 用官方 checksums.txt 校验下载文件；Gitee 的文件名带 ./ 前缀，用 grep -F 匹配。
    && glab_expected="$(grep -F "${glab_deb}" /tmp/glab-checksums.txt | awk '{print $1}' | head -n 1)" \
    && { [ -n "${glab_expected}" ] \
         && [ "${glab_expected}" = "$(sha256sum "/tmp/${glab_deb}" | awk '{print $1}')" ] \
         || { echo "SHA-256 校验失败：${glab_deb}" >&2; exit 1; }; } \
    && gt_expected="$(grep -F "${gt_deb}" /tmp/gt-checksums.txt | awk '{print $1}' | head -n 1)" \
    && { [ -n "${gt_expected}" ] \
         && [ "${gt_expected}" = "$(sha256sum "/tmp/${gt_deb}" | awk '{print $1}')" ] \
         || { echo "SHA-256 校验失败：${gt_deb}" >&2; exit 1; }; } \
    && gitee_expected="$(grep -F "${gitee_tar}" /tmp/gitee-checksums.txt | awk '{print $1}' | head -n 1)" \
    && { [ -n "${gitee_expected}" ] \
         && [ "${gitee_expected}" = "$(sha256sum "/tmp/${gitee_tar}" | awk '{print $1}')" ] \
         || { echo "SHA-256 校验失败：${gitee_tar}" >&2; exit 1; }; } \
    # 安装两个 .deb，apt 会解析依赖；gitee 只取压缩包内的二进制。
    && apt-get install -y --no-install-recommends "/tmp/${glab_deb}" "/tmp/${gt_deb}" \
    && tar -xzf "/tmp/${gitee_tar}" -C /tmp gitee \
    && install -m 0755 /tmp/gitee /usr/local/bin/gitee \
    # 清理下载物和 apt 索引，控制镜像体积。
    && rm -rf "/tmp/${glab_deb}" "/tmp/${gt_deb}" "/tmp/${gitee_tar}" \
        /tmp/glab-checksums.txt /tmp/gt-checksums.txt /tmp/gitee-checksums.txt /tmp/gitee \
    && rm -rf /var/lib/apt/lists/* \
    # 输出实际安装版本，并在命令缺失时让构建失败。
    && glab --version \
    && gt --version \
    && gitee --version \
    && command -v glab \
    && command -v gt \
    && command -v gitee

# ============================================================================
# 安装 uv、Playwright 本体、Playwright Test 和 Playwright 专用 Chromium
# ============================================================================
# uv 没有 Debian 13 官方包，使用 Astral 官方安装器。
# Playwright 安装在独立目录 /opt/playwright，避免污染项目依赖；
# 同时下载与 Playwright 版本配套的 Chromium 浏览器和系统依赖。
# @playwright/mcp 单独安装在 /opt/playwright-mcp，避免它的依赖版本影响测试包。
#
# NODE_PATH 让任意工作目录中的 CommonJS 脚本可以直接 require("playwright")；
# 根目录 /node_modules 软链接让 ESM 的 import 写法也能找到全局 Playwright 包；
# PLAYWRIGHT_BROWSERS_PATH 固定浏览器安装位置，保证运行时能找到浏览器。
ENV NODE_PATH=/opt/playwright/node_modules \
    PLAYWRIGHT_BROWSERS_PATH=/ms-playwright

# 复制 Playwright MCP 的启动包装、构建检查和启动配置脚本。
# 这些脚本需要参与下面的构建验证，所以提前复制。
COPY image/playwright-mcp-run.sh /usr/local/bin/playwright-mcp-run
COPY image/check-playwright-mcp.cjs /usr/local/bin/check-playwright-mcp.cjs
COPY image/configure-playwright-mcp.cjs /usr/local/bin/configure-playwright-mcp.cjs

RUN curl -LsSf https://astral.sh/uv/install.sh \
        | env UV_INSTALL_DIR=/usr/local/bin UV_NO_MODIFY_PATH=1 sh \
    && apt-get update \
    # 在独立目录初始化一个 Node 项目并安装 Playwright 与 @playwright/test。
    && mkdir -p /opt/playwright /ms-playwright \
    && (cd /opt/playwright \
        && npm init --yes >/dev/null \
        && npm install --omit=dev "playwright@${PLAYWRIGHT_VERSION}" "@playwright/test@${PLAYWRIGHT_VERSION}") \
    # 提供全局 playwright 命令，同时保留 /opt/playwright 的模块路径。
    && ln -sf /opt/playwright/node_modules/.bin/playwright /usr/local/bin/playwright \
    # 让任意项目目录中的 ESM import 也能向上查找到这里的 node_modules。
    && test ! -e /node_modules \
    && ln -s /opt/playwright/node_modules /node_modules \
    # 下载 Playwright 专用 Chromium，并用官方 --with-deps 补齐运行库。
    && playwright install --with-deps chromium \
    # 为 Chromium 提供稳定路径，供 Playwright MCP 复用，不再下载第二份浏览器。
    && chromium_bin="$(find /ms-playwright -path '*/chromium-*/chrome-linux*/chrome' -type f -print -quit)" \
    && test -n "$chromium_bin" \
    && ln -sfn "$chromium_bin" /usr/local/bin/playwright-chromium \
    # 单独安装 Playwright MCP，提供全局 playwright-mcp 命令。
    && mkdir -p /opt/playwright-mcp \
    && (cd /opt/playwright-mcp \
        && npm init --yes >/dev/null \
        && npm install --omit=dev "@playwright/mcp@${PLAYWRIGHT_MCP_VERSION}") \
    && ln -sf /opt/playwright-mcp/node_modules/.bin/playwright-mcp /usr/local/bin/playwright-mcp \
    && chmod 0755 /usr/local/bin/playwright-mcp-run /usr/local/bin/check-playwright-mcp.cjs /usr/local/bin/configure-playwright-mcp.cjs \
    && npm cache clean --force \
    && rm -rf /var/lib/apt/lists/* \
    # 输出关键工具版本并在缺失时让构建失败。
    && python3 --version \
    && pip --version \
    && uv --version \
    # 实际创建并删除一个临时 venv，确认 python3-venv 可用。
    && python3 -m venv /tmp/venv-check \
    && /tmp/venv-check/bin/python --version \
    && rm -rf /tmp/venv-check \
    # 验证 Playwright 命令、模块、浏览器目录和 MCP 命令都存在。
    && playwright --version \
    && command -v playwright \
    && command -v playwright-mcp \
    && test -x /usr/local/bin/playwright-chromium \
    && test -n "$(find /ms-playwright -mindepth 1 -maxdepth 1 -type d -print -quit)" \
    # 验证 CommonJS 和 ESM 两种 import/require 写法都能找到全局安装的包。
    && (cd /tmp \
        && node --input-type=module -e 'import { chromium } from "playwright"; import { test, expect } from "@playwright/test"; if (!chromium || !test || !expect) throw new Error("Playwright ESM import failed"); console.log("Playwright ESM import OK");') \
    # 真正启动一次 Playwright 自带 Chromium，验证浏览器和系统依赖完整。
    # 容器以 root 运行，Playwright 的 chromiumSandbox 默认关闭，无需手工加 --no-sandbox。
    && node -e 'const { chromium } = require("playwright"); (async () => { const browser = await chromium.launch(); const page = await browser.newPage(); await page.setContent("<title>playwright-ok</title>"); if (await page.title() !== "playwright-ok") throw new Error("unexpected page title"); await browser.close(); console.log("Playwright Chromium launch OK"); })().catch((error) => { console.error(error); process.exit(1); });' \
    # 验证 Playwright MCP 能启动并复用已有 Chromium 打开测试页面。
    && playwright-mcp --version \
    && node /usr/local/bin/check-playwright-mcp.cjs \
    && gh --version \
    && psql --version \
    && /usr/lib/postgresql/16/bin/postgres --version \
    && cmake --version \
    && vim --version | head -n 1 \
    && zip -v | head -n 1 \
    && less --version | head -n 1 \
    && htop --version \
    && pkg-config --version \
    # 验证命令行工具确实存在。
    && command -v vim \
    && command -v zip \
    && command -v less \
    && command -v htop \
    && command -v cmake \
    && command -v pkg-config \
    && command -v ip \
    && command -v lsof \
    && command -v strace \
    && command -v dig \
    && command -v ping \
    && command -v nc \
    && command -v traceroute \
    && command -v runuser \
    && command -v setpriv \
    && command -v fc-list \
    # 验证 zh_CN locale 和中文 Noto 字体已经生效。
    && locale -a | grep -qi '^zh_CN' \
    && test -n "$(fc-list :lang=zh -f '%{family}\n' | head -n 1)" \
    # 构建阶段始终使用 npm 官方源获取最新包。
    # 所有安装完成后，再把镜像运行时的默认 npm 源切换为国内加速源。
    # 这样不会影响本次构建的版本选择，但容器启动后 AI/用户 npm install 更快。
    && npm config set registry https://registry.npmmirror.com/ --location=user \
    && npm config get registry | grep -qx 'https://registry.npmmirror.com/'

# 复制容器初始化脚本。
# 它负责设置 root 密码、生成 SSH 配置和 host key，
# 最后通过 exec "$@" 启动下面 CMD 指定的主进程。
COPY docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh

# 复制 dsh Web 启动包装脚本。
# dsh 拒绝监听 0.0.0.0，因此该脚本让 dsh 只监听容器回环地址 127.0.0.1:3081，
# 真正的 0.0.0.0:3080 公开监听由 dsh-proxy 完成。
# 脚本还会从 dsh 启动日志中捕获真实随机 token，供代理转换成 Compose 中的固定 token。
COPY start-dsh-web.sh /usr/local/bin/start-dsh-web.sh

# 复制 Kimi Web 启动包装脚本。
# 它把 Compose 中的 KIMI_CODE_TOKEN 写入持久化的 server.token，
# 再以 0.0.0.0:58627 启动 Kimi Web。
COPY start-kimi-web.sh /usr/local/bin/start-kimi-web.sh

# 复制 PostgreSQL 16 初始化/启动脚本。
# 首次启动在持久化目录中 initdb，后续直接以前台方式启动 postgres，
# 以便 Supervisor 监控和自动重启。
COPY start-postgres.sh /usr/local/bin/start-postgres.sh

# 复制 DeepSeek Harness Web 反向代理。
# 代理监听 0.0.0.0:3080，把请求中的 Host 改写为 127.0.0.1:3081 并删除 Origin，
# 再转发给内部 dsh。这样任意浏览器访问 IP 或域名都无需配置 trusted-host 白名单。
# 代理同时转发 HTTP、SSE、WebSocket 和 dsh 的 /api/remote.mux 长连接。
COPY dsh-proxy.cjs /usr/local/bin/dsh-proxy.cjs

# 用自定义 Supervisor 配置替换软件包的默认配置。
# 配置中定义了 sshd、postgres、opencode serve、dsh web、dsh-proxy 和 kimi web
# 六个内置服务，以及可选的 nocobase-runner，并提供日志转发和自动重启策略。
COPY supervisord.conf /etc/supervisor/supervisord.conf

# 复制 NocoBase 执行机的启动包装脚本。
# 镜像不预装 runner：下载接口必须带一次性注册 token，无法在构建阶段安全获取。
# 使用者完成一次性注册后，由 Supervisor 调用本脚本启动并托管 runner；
# 未安装或未注册时脚本正常退出，不影响其他服务和 healthcheck。
COPY start-nocobase-runner.sh /usr/local/bin/start-nocobase-runner.sh

# 复制全服务健康检查脚本。
# Docker 健康检查会同时验证 Supervisor 进程状态、监听端口、
# PostgreSQL 就绪状态以及 OpenCode、DSH 和 Kimi 的 HTTP 响应。
COPY healthcheck.sh /usr/local/bin/healthcheck.sh

# 将自包含的部署 compose 文件打包进镜像。
# 文件已经固定使用 GHCR 镜像地址，所有密码、端口和数据目录都直接写在文件里，
# 不读取 .env，也不需要构建时替换任何占位符。
COPY docker-compose.yaml /opt/docker-debian13/docker-compose.yaml

# 打包默认 AI 约束文件。
# - /opt/docker-debian13/AGENTS.md 是镜像内永久模板；
# - /workspaces/AGENTS.md 是默认工作区副本，供未挂载工作区时直接使用；
# - 运行时如果 /workspaces 是空挂载目录，entrypoint 会把模板复制进去，
#   但不会覆盖用户已经存在的 AGENTS.md。
COPY image/AGENTS.md /opt/docker-debian13/AGENTS.md
COPY image/AGENTS.md /workspaces/AGENTS.md

# 打包 DeepSeek Harness 的 Playwright MCP 补丁文件。
# start-dsh-web.sh 启动 dsh web 时通过 --patch 加载，不需要修改用户的 DSH 配置。
COPY image/playwright-mcp.cordis.yml /opt/docker-debian13/playwright-mcp.cordis.yml

# 确保容器初始化、启动和健康检查脚本都具有可执行权限。
RUN chmod 0755 \
    /usr/local/bin/docker-entrypoint.sh \
    /usr/local/bin/start-dsh-web.sh \
    /usr/local/bin/start-kimi-web.sh \
    /usr/local/bin/start-postgres.sh \
    /usr/local/bin/start-nocobase-runner.sh \
    /usr/local/bin/healthcheck.sh \
    /usr/local/bin/playwright-mcp-run \
    /usr/local/bin/check-playwright-mcp.cjs \
    /usr/local/bin/configure-playwright-mcp.cjs

# 容器以 root 运行，而 /workspaces 由宿主机用户挂载，git 会因此拒绝操作这些仓库。
# 在系统级配置中信任 /workspaces 下的仓库，确保 OpenCode 的变更审查、快照和
# /undo 正常工作；entrypoint 每次启动也会重新写入，这里提前写进镜像以覆盖自定义入口的场景。
RUN git config --system --replace-all safe.directory '/workspaces/*'

# 容器以 root 运行。
# 启动脚本需要修改 root 密码、写入 /etc/ssh 并启动 sshd，因此需要 root 权限。
# OpenCode 和 DeepSeek Harness 也直接以 root 身份操作 /workspaces，不另建用户。
# 注意：root 对挂载目录的写入也会影响宿主机上的对应文件，应妥善保护挂载目录。
USER root

# 设置默认工作目录。
# OpenCode 和 DeepSeek Harness 都在这个目录中运行，
# 挂载项目后可以直接操作 /workspaces 下的代码。
WORKDIR /workspaces

# 声明镜像预期提供服务的端口：
# - 22：SSH，由 Compose 映射为宿主机 2222。
# - 2001-2005：预留给开发服务，由 Compose 映射为相同宿主机端口。
# - 3080：DeepSeek Harness Web，由 Compose 映射为宿主机 2224。
# - 5432：PostgreSQL 16 的容器端口，由 Compose 映射为宿主机 2223。
# - 4096：OpenCode Web（v2 官方默认端口），由 Compose 映射为宿主机 2225。
# - 58627：Kimi Code Web，由 Compose 映射为宿主机 2226。
# EXPOSE 只是镜像元数据，不会自动发布端口；实际映射以 compose.yaml 的 ports 为准。
EXPOSE 22 2001-2005 3080 5432 4096 58627

# 每次启动容器时首先执行初始化脚本。
# ROOT_PASSWORD、OPENCODE_PASSWORD、KIMI_CODE_PASSWORD 等运行时配置
# 由 Compose 传入，不直接写入镜像，避免把密码或地址固定到镜像层中。
ENTRYPOINT ["/usr/local/bin/docker-entrypoint.sh"]

# 初始化脚本完成后，默认启动 supervisord。
# - -n：以前台模式运行，保证 Supervisor 退出时容器也会退出。
# - -c：指定上面复制的配置文件。
# Supervisor 再按照配置同时启动 SSH、PostgreSQL、OpenCode、DSH、dsh 代理和 Kimi：
# - /usr/sbin/sshd -D -e
# - /usr/local/bin/start-postgres.sh
#   其内部 postgres 以 postgres 系统用户运行，监听 0.0.0.0:5432
# - opencode serve --hostname 0.0.0.0 --port 4096
# - /usr/local/bin/start-dsh-web.sh
#   其内部 dsh 监听 127.0.0.1:3081，并捕获真实 token
# - node /usr/local/bin/dsh-proxy.cjs
#   对外监听 0.0.0.0:3080，改写 Host/Origin、转换固定 token 后转发到 127.0.0.1:3081
# - /usr/local/bin/start-kimi-web.sh
#   写入固定 Kimi token 后启动 Kimi Code Web，对外监听 0.0.0.0:58627
# - /usr/local/bin/start-nocobase-runner.sh
#   可选：已安装并注册 NocoBase 执行机时启动 runner；未安装时正常退出
# 因而不需要在容器内安装或运行 systemd。
CMD ["/usr/bin/supervisord", "-n", "-c", "/etc/supervisor/supervisord.conf"]
