# 🔍 Code Q&A Agent

基于 LLM Agent 的代码库智能问答服务。使用 **Agentic 方式**（主动搜索 + 阅读 + 推理）取代传统向量检索，实现对代码库的深度理解和问答。

## 架构

```
┌─ 用户 (浏览器) ──┐
│  Chainlit Chat UI │
└────────┬──────────┘
         │
┌────────▼──────────┐
│  LangGraph Agent  │
│  ┌──────────────┐ │
│  │  ReAct Loop  │ │
│  │  ┌────────┐  │ │
│  │  │  LLM   │◄─┼─┼── OpenAI / Anthropic / Ollama
│  │  └───┬────┘  │ │
│  │      │       │ │
│  │  ┌───▼────┐  │ │
│  │  │ Tools  │  │ │
│  │  │·grep   │  │ │
│  │  │·find   │  │ │
│  │  │·read   │  │ │
│  │  │·ls     │  │ │
│  │  └────────┘  │ │
│  └──────────────┘ │
└────────┬──────────┘
         │ (read-only)
┌────────▼──────────┐
│  Target Codebase  │
│  (volume mount)   │
└───────────────────┘
```

## 快速开始

### 1. 配置环境变量

```bash
cd code-qa-agent
cp .env.example .env
# 编辑 .env，填入你的 LLM API Key
```

### 2. Docker Compose 部署（推荐）

```bash
# WORKSPACE_PATH 指向你要分析的代码库
WORKSPACE_PATH=/path/to/your/codebase docker compose up --build
```

浏览器打开 http://localhost:8000

### 3. 本地直接运行

```bash
# 需要 Python 3.12+, ripgrep
pip install -r requirements.txt

# 设置要分析的代码库路径
export CQA_WORKSPACE_PATH=/path/to/your/codebase

chainlit run app.py
```

## 配置项

| 环境变量 | 默认值 | 说明 |
|---------|--------|------|
| `CQA_LLM_PROVIDER` | `openai` | LLM 提供商: `openai` \| `anthropic` |
| `CQA_LLM_MODEL` | `gpt-4o` | 模型名称 |
| `CQA_LLM_API_KEY` | — | API Key |
| `CQA_LLM_BASE_URL` | — | 自定义 API 端点 (Ollama/vLLM) |
| `CQA_WORKSPACE_PATH` | `/workspace` | 目标代码库路径 |
| `SYSTEM_PROMPT_PATH` | `./system_prompt.md` | Docker Compose 宿主机提示词文件路径；支持绝对路径或相对 compose 文件的 `..` 路径，挂载到容器 `/app/prompts/system_prompt.md` |
| `CQA_SYSTEM_PROMPT_PATH` | `system_prompt.md` | 应用读取的系统提示词**容器内路径**；相对路径基于应用目录（`/app`），文件不存在时启动失败 |
| `CQA_AUTH_USERS` | `{}` | 网页登录账号 `{"用户名":"bcrypt hash"}`；为空则不校验密码 |
| `CQA_MCP_SERVERS` | `{}` | 外部远程 MCP 服务配置 JSON，如 `{"dgate":{"type":"remote","url":"https://...","headers":{"Authorization":"Bearer <ACCESS_TOKEN>"}}}`；`headers` 用于静态鉴权，单个服务可加 `"allowed_tools":["tool1"]` 过滤工具 |
| `CHAINLIT_AUTH_SECRET` | — | JWT 签名密钥，启用登录时必填 |

系统提示词不再写死在代码里，默认读取应用目录下的 `system_prompt.md`，可通过 `CQA_SYSTEM_PROMPT_PATH` 指定其他文件。Chainlit UI 和 MCP Server 都会在启动阶段校验文件可读，并在**每次提问前**重新读取该文件，因此后续只需要修改该 Markdown 文件即可调整问答约束；路径或文件配置错误时服务会在启动时直接失败。

### 附件持久化

Chainlit 上传的截图、文本等附件由 `LocalStorageClient` 持久化到容器内 `/app/public/uploads`，并通过 `/public/uploads/<hash>` 访问。上传 `.zip` 时会在内存中解压并转成 LLM 可读内容：先发送文件清单，再按类型转发文本、图片，并解析 `.xlsx` 与 `.pdf` 文本（解析失败或不支持的格式只保留在清单中）。为避免 zip 炸弹，最多处理前 50 个文件、解压后总计不超过 50MB，单个附件文本超过 10000 字符会截断。`docker-compose.yml` 已为 `code-qa-agent` 挂载命名卷 `uploads-data`，容器重建后仍可访问历史附件；自定义 Compose 部署时需保留该卷挂载：

```yaml
services:
  code-qa-agent:
    volumes:
      - uploads-data:/app/public/uploads

volumes:
  uploads-data:
```

### 为多个部署配置不同系统提示词

使用本仓库的 `docker-compose.yml` 时，在 `docker-compose.yml` 同级目录的 `.env` 或 shell 中设置宿主机路径 `SYSTEM_PROMPT_PATH` 即可（支持绝对路径或相对 compose 文件的 `..` 路径）：

```bash
# 相对 compose 文件所在目录，指向其他 repo
SYSTEM_PROMPT_PATH=../other-repo/prompts/system_prompt.md docker compose up -d
# 或绝对路径
SYSTEM_PROMPT_PATH=/Users/me/other-repo/prompts/system_prompt.md docker compose up -d
```

Compose 会把它挂载到容器内 `/app/prompts/system_prompt.md`，并设置 `CQA_SYSTEM_PROMPT_PATH=/app/prompts/system_prompt.md`。

> 注意：`CQA_SYSTEM_PROMPT_PATH` 始终是**容器内路径**，直接填宿主机绝对路径或 `../...` 不会自动跨容器读取宿主机文件；宿主机路径必须通过 `volumes` 挂载（或使用上面的 `SYSTEM_PROMPT_PATH`）。`docker-compose.secure.yml` 叠加时，`SYSTEM_PROMPT_PATH` 需放在 shell 或 `--env-file` 中供 Compose 插值。

自定义 `docker-compose.yml` 时同样挂载提示词文件并设置容器内路径：

```yaml
services:
  code-qa-agent:
    environment:
      - CQA_SYSTEM_PROMPT_PATH=/app/prompts/system_prompt.md
    volumes:
      - ../other-repo/prompts/system_prompt.md:/app/prompts/system_prompt.md:ro

  mcp-server:
    environment:
      - CQA_SYSTEM_PROMPT_PATH=/app/prompts/system_prompt.md
    volumes:
      - ../other-repo/prompts/system_prompt.md:/app/prompts/system_prompt.md:ro
```

### 使用 Ollama 本地模型

```env
CQA_LLM_PROVIDER=openai
CQA_LLM_MODEL=qwen2.5-coder:32b
CQA_LLM_API_KEY=ollama
CQA_LLM_BASE_URL=http://host.docker.internal:11434/v1
```

### 配置网页登录账号

网页版支持两种模式：

- **配置了 `CQA_AUTH_USERS`**：强制校验用户名/密码，密码只保存 bcrypt hash。
- **`CQA_AUTH_USERS` 为空**（默认）：不校验密码，任意非空用户名都能登录。适用于内网、无需认证的部署；用户名仍用于区分会话历史，任何人都能创建自己的会话记录。

> 对外暴露的部署必须配置账号。未配置账号时启动日志会打印一条 warning 提醒。
> 即使不校验密码，登录页仍然存在；`CHAINLIT_AUTH_SECRET` 仍为必填（用于签发 JWT）。

```bash
# 1. 生成密码 hash（交互输入密码）
python -c "import bcrypt,getpass; print(bcrypt.hashpw(getpass.getpass().encode(), bcrypt.gensalt()).decode())"

# 2. # 2. 生成 JWT 签名密钥
chainlit create-secret
```

`CHAINLIT_AUTH_SECRET` 缺失时 `docker compose` 会直接拒绝启动，不会静默使用空密钥。

把结果写入 `.env`（用单引号包住 JSON，避免 Docker Compose 插值 bcrypt hash 中的 `$`）：

```env
CQA_AUTH_USERS='{"alice":"$2b$12$..."}'
CHAINLIT_AUTH_SECRET=...
```

每个用户名拥有独立的会话历史；多人使用时请为每个人单独配置账号。

## Agent 工具集

| 工具 | 功能 | 底层实现 |
|------|------|---------|
| `list_directory` | 查看目录树 | Python pathlib |
| `find_files` | 按模式查找文件 | Python glob |
| `grep_code` | 搜索代码内容 | ripgrep (rg) |
| `read_file` | 读取文件内容 | Python + 行号范围 |
| `get_repo_map` | 生成全库符号地图 | tree-sitter AST 解析 |
| `get_symbols` | 提取单文件符号 | tree-sitter AST 解析 |

`get_repo_map` 借鉴了 [Aider](https://github.com/Aider-AI/aider) 的 repo-map 思路，通过 tree-sitter 解析源码 AST，提取函数、类、方法签名，生成全库"目录索引"。支持 20+ 种语言（Python, Java, Go, Rust, TypeScript, C/C++, Kotlin 等）。

## 工作原理

与传统 RAG（Chunk → Embed → Vector Search → LLM）不同，本工具采用 **Agentic 方式**：

1. **理解问题** — LLM 分析用户提问，制定搜索策略
2. **主动导航** — 使用工具浏览目录、搜索代码、阅读文件
3. **多轮迭代** — 根据中间结果调整搜索方向，追踪调用链
4. **综合回答** — 基于实际阅读的代码，给出带引用的精确回答

这种方式在理解代码结构、追踪调用关系、解释设计决策等方面，显著优于纯向量检索。

## License

MIT
