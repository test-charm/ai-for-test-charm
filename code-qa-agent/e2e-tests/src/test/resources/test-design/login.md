# 登录接口测试设计

## 范围

覆盖 `code-qa-agent` 的 Chainlit `/login` 端点（`password_auth_callback`），验证 bcrypt 密码校验成功与失败分支，以及 `CQA_AUTH_USERS` 为空时的无密码模式（见 `login_noauth.feature`）。

## 被测代码

```python
# app.py
@cl.password_auth_callback
async def auth_callback(username: str, password: str) -> cl.User | None:
    identifier = username.strip()
    password_hash = settings.auth_users.get(identifier, "")

    if not settings.auth_users:
        user = cl.User(identifier=identifier, metadata={"role": "user"}) if identifier else None
    elif password_hash and bcrypt.checkpw(password.encode(), password_hash.encode()):
        user = cl.User(identifier=identifier, metadata={"role": "user"})
    else:
        user = None
    ...
    return user
```

账号来自 `CQA_AUTH_USERS`（`{"用户名": "bcrypt hash"}`）。未配置任何账号时不做密码校验，任意非空用户名均可登录（见“无密码模式”）；启动时会打印 warning。

## 输入因子

| 因子 | 取值/等价类 | 说明 |
| --- | --- | --- |
| `CQA_AUTH_USERS` | 空 `{}`；含账号 | 空 = 无密码模式；含账号 = 强制 bcrypt 校验。 |
| `username` | 空白字符串；已配置用户名；未配置用户名 | 登录前先 `strip()`，再按大小写敏感精确匹配。无密码模式下任意非空用户名均可登录；有账号时空/未配置查询不到 hash，返回 `None`。 |
| `password` | 正确密码；错误密码；超过 72 字节 | 仅在有账号时参与比对；bcrypt 对超过 72 字节的密码抛异常，Chainlit 包装层捕获后同样返回 401。 |

## 输出因子

| 因子 | 说明 |
| --- | --- |
| 登录响应 | 失败返回 `401` + `{"detail": "credentialssignin"}`；成功返回 `200` + `{"success": true}` 并设置 JWT Cookie。 |

## 流程图

```text
[POST /login]
     │
     ▼
{CQA_AUTH_USERS 为空?} ─┬─ Yes ─→ {username.strip() 非空?} ─┬─ Yes ─→ 200
                        │                                   └─ No  ─→ 401
                        │
                        └─ No ──→ {该用户已配置?} ─┬─ No ──────────────→ 401
                                                   └─ Yes ─→ {bcrypt 通过?} ─┬─ Yes ─→ 200
                                                                             └─ No  ─→ 401
```

## 用例设计（配置了账号）

| 用例名 | `username` | `password` | 期望输出 |
| --- | --- | --- | --- |
| 用户名为空登录失败 | `" "`（空白） | 任意 | `code=401`，`detail=credentialssignin` |
| 用户名不存在登录失败 | `"nobody"`（未配置） | 任意 | `code=401`，`detail=credentialssignin` |
| 密码错误登录失败 | 已配置用户名 | 错误密码 | `code=401`，`detail=credentialssignin` |
| 密码超过72字节登录失败 | 已配置用户名 | 80 个 `a` | `code=401`，`detail=credentialssignin` |
| 有效用户名密码登录成功 | 已配置用户名 | 正确密码 | `code=200`，`success=true` |

e2e 环境使用固定测试账号 `joseph` / `test-password`（hash 配置在 `e2e-tests/docker-compose.yml` 的 `CQA_AUTH_USERS`）。

## 无密码模式

`CQA_AUTH_USERS` 为空时不校验密码，任意非空用户名均可登录；用户名为空仍返回 401。该模式由 `noauth` profile（`CQA_AUTH_USERS={}`）运行 `login_noauth.feature` 覆盖。该 profile 将 `e2e-tests/noauth.env` 挂载为 `/app/.env`，避免仓库根 `.env` 中的账号被 pydantic-settings 合并进来。

| 用例名 | `username` | `password` | 期望输出 |
| --- | --- | --- | --- |
| 任意密码均可登录 | `"intern"` | 任意 | `code=200`，`success=true` |
| 用户名为空登录失败 | `" "` | 任意 | `code=401`，`detail=credentialssignin` |

## 覆盖性检查

- `CQA_AUTH_USERS` 为空且用户名非空 → `User` → 200：已覆盖（noauth）。
- `CQA_AUTH_USERS` 为空且用户名为空 → `None` → 401：已覆盖（noauth）。
- 有账号且 `password_hash` 为空（空白/未知用户名）→ `None` → 401：已覆盖。
- 有账号且 `bcrypt.checkpw` 为假 → `None` → 401：已覆盖。
- 密码超过 bcrypt 的 72 字节上限 → 异常被 Chainlit 包装层捕获 → 401：已覆盖。
- 有账号且校验通过 → `User` → 200：已覆盖。

> 启动时的“认证未启用”warning 只是日志，没有测试断言。
>
> `app.py` 顶部的 coverage bootstrap 在模块导入过程中启动，当前模块帧中此后的行不会被 tracer 记录，因此报告中的 `def`/装饰器行及 bootstrap 行显示为 missing；`auth_callback` 中 `_save_coverage()` 的 stop/start 也会丢失同帧 `return user` 的行数据。这些属于既有采集机制限制，分支行为已由上述用例的 HTTP 断言覆盖。
