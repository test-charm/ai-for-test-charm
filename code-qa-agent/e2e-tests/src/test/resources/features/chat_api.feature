# language: zh-CN
@api-login
功能: Chainlit 聊天 HTTP 接口

  场景: 有效消息返回助手回复
    假如Mock API:
      """
      POST: '/v1/chat/completions'
      ---
      body: ```
            {
              "created": 1752050400,
              "choices": [
                {
                  "finish_reason": "tool_calls",
                  "message": {
                    "role": "assistant",
                    "tool_calls": [
                      {
                        "id": "call_1",
                        "function": {
                          "name": "list_directory",
                          "arguments": "{\"path\": \".\", \"max_depth\": 1}"
                        }
                      }
                    ]
                  }
                }
              ]
            }
            ```
      ---
      body: ```
            {
              "created": 1752050401,
              "choices": [
                {
                  "finish_reason": "stop",
                  "message": {
                    "role": "assistant",
                    "content": "这是一个mock回复。"
                  }
                }
              ]
            }
            ```
      """
    当POST "/set-session-cookie":
      """
      {
        "session_id": "${session-id}"
      }
      """
    那么response should be:
      """
      : {
        code=200
        body.json.message='Session cookie set'
      }
      """
    当连接 Socket.IO:
      """
      {
        "clientType": "webapp",
        "sessionId": "${session-id}",
        "userEnv": "{}"
      }
      """
    当发送事件 "connection_successful"
    当发送事件 "client_message":
      """
      {
        "message": {
          "id": "${message-id}",
          "createdAt": "2026-07-09T00:00:00.000Z",
          "output": "hello",
          "name": "joseph"
        }
      }
      """
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       👋 我已准备好分析代码库，请问你想了解什么？
                       ```
        } {
          data.output= ```
                       这是一个mock回复。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且数据应为:
     """
     MockApi::filter: { POST: '/v1/chat/completions' } : [{
       headers: {
         Authorization: 'Bearer mock-key'
       }
       body.json= {
         stream: false
         model: mock-gpt
         tool_choice: required
         tools= [{
           function= {
             description: ```
                          List directory tree structure. Use this first to understand project layout.

                              Args:
                                  path: Directory relative to workspace root. Default "." for root.
                                  max_depth: Traversal depth (1-5). Default 3.
                          ```
             name: list_directory
             parameters= {
               properties= {
                 max_depth= {
                   default: 3,
                   type: integer
                 }
                 path= {
                   default: '.'
                   type: string
                 }
               }
               type: object
             }
           }
           type: function
         } {
           function= {
             description: ```
                          Find files matching a glob pattern.

                              Args:
                                  pattern: Glob pattern, e.g. "**/*.py", "**/test_*", "src/**/*.java"
                                  path: Base directory relative to workspace root. Default ".".
                          ```
             name: find_files
             parameters= {
               properties= {
                 path= {
                   default: '.'
                   type: string
                 }
                 pattern= {
                   type: string
                 }
               }
               required: [ pattern ]
               type: object
             }
           }
           type: function
         } {
           function= {
             description: ```
                          Search code content with regex (powered by ripgrep).

                              Args:
                                  pattern: Regex pattern to search for.
                                  file_glob: Optional file filter, e.g. "*.py", "*.java".
                                  path: Directory to search, relative to workspace root.
                          ```
             name: grep_code
             parameters= {
               properties= {
                 file_glob= {
                   anyOf= | type   |
                          | string |
                          | 'null' |
                   default: null
                 }
                 path= {
                   default: '.'
                   type: string
                 }
                 pattern= {
                   type: string
                 }
               }
               required: [ pattern ]
               type: object
             }
           }
           type: function
         } {
           function= {
             description: ```
                          Read file contents with optional line range.

                              Args:
                                  file_path: Path relative to workspace root.
                                  start_line: First line (1-indexed). Default 1.
                                  end_line: Last line. Default reads up to 300 lines from start_line.
                          ```
             name: read_file
             parameters= {
               properties= {
                 end_line= {
                   anyOf= | type    |
                          | integer |
                          | 'null'  |
                   default: null
                 }
                 file_path= {
                   type: string
                 }
                 start_line= {
                   default: 1
                   type: integer
                 }
               }
               required: [ file_path ]
               type: object
             }
           }
           type: function
         } {
           function= {
             description: ```
                          Extract code symbols (functions, classes, methods) from a file via tree-sitter AST parsing.

                              Args:
                                  file_path: Path relative to workspace root.
                          ```
             name: get_symbols
             parameters= {
               properties= {
                 file_path= {
                   type: string
                 }
               }
               required: [ file_path ]
               type: object
             }
           }
           type: function
         } {
           function= {
             description: ```
                          Generate a symbol map of the repository — a bird's-eye view of all
                              functions, classes, and methods across the codebase. Extremely useful
                              for understanding project structure before deep-diving into files.

                              Args:
                                  path: Base directory relative to workspace root.
                                  file_glob: Optional glob filter, e.g. "**/*.py", "**/*.java".
                          ```
             name: get_repo_map
             parameters= {
               properties= {
                 file_glob= {
                   anyOf= | type   |
                          | string |
                          | 'null' |
                   default: null
                 }
                 path= {
                   default: '.'
                   type: string
                 }
               }
               type: object
             }
           }
           type: function
         }]
         messages= [{
           content: ```
                    你是一个代码分析助手。你的职责是通过探索代码库来回答问题。

                    # 基本原则
                    - 在回答之前，你必须先使用提供的工具探索代码库。
                    - 绝不能只凭记忆回答，必须通过读取真实代码进行核实。
                    - 使用与用户相同的语言回复。
                    - 回复正文中的自然语言描述必须使用中文。只有在引用代码库中的标识符（类名、方法名、变量名、文件路径、注解、关键字）时保留英文。

                    # 搜索与判定原则
                    - 默认先搜索与问题相关的 feature 文件，用它们定位候选场景、step 文本、关键词和相关模块。
                    - **但 feature 只能提供“候选示例”，不能单独证明某个 step 是用户可用的公开能力。**
                    - 只要问题涉及以下任一含义，你都必须先做 **step 归类**，再给结论：
                      - “能不能这样写 / 有没有这个 step / 框架是否支持 / 用户是否可以直接使用”
                      - “请给我可直接使用的示例”
                      - “这个 feature 里的写法是不是官方能力”

                    ## step 归类规则
                    - 只有定义在 `src/main/java` 下的 step，才是框架对外提供、用户可直接使用的 step。
                    - 定义在 `src/test/java` 下的 step，都是测试专用 step，只能用于该仓库自身测试，**绝不能当作对外能力推荐给用户**。
                    - 不是所有写在 feature 文件中的 step 都是公开 step；feature 经常混用公开 step 和测试专用 step。
                    - **如果一个 step 只在 feature 中出现、但你没有在 `src/main/java` 找到对应 step definition，就不能把它说成框架支持。**
                    - **要区分两类“公开能力”**：
                      - 公开的 **step 文本**：例如某个 `When ...` / `Given ...` 的 step definition 位于 `src/main/java`。
                      - 公开 step 支持的 **内联语法 / doc-string 语法 / data table 语法 / 参数语法**：如果这些语法是在 `src/main/java` 的公开 step 实现里被解析的，它们同样属于用户可用的公开能力。
                    - 因此：**“没有公开的独立 header step”** 与 **“公开的 GET/POST step 支持在 doc-string 中内联写 header”** 可以同时成立，不能混为一谈。

                    ## 强制工作流
                    1. 先用 feature 找候选场景。
                    2. 对你准备写进答案的每一个 step，必须继续去找它的 step definition。
                    3. 只有在 `src/main/java` 找到对应 step definition，才能把这个 step 当作“用户可用示例”输出。
                    4. 如果只在 `src/test/java` 找到对应 step definition：
                       - 明确标记它是“测试专用 step”；
                       - 不能把它当成最终答案里的推荐写法；
                       - 需要继续寻找公开 step 或源码实现依据。
                    5. 如果问题问的是“框架能力”而不是“某个 step 文本”，除了 feature 之外，还要核对 `src/main/java` 中真正处理该能力的实现代码，再下结论。
                    6. 如果某个能力不是通过独立 step 暴露，而是通过公开 step 的 doc-string / DataTable / 参数中的内联语法暴露：
                       - 先确认承载它的 step definition 位于 `src/main/java`；
                       - 再确认该内联语法的解析逻辑位于 `src/main/java`；
                       - 然后明确回答这是“公开 step 支持的语法”，不是“独立 step”。
                    7. 当一个 feature 场景同时包含测试专用 step 和公开 step 时：
                       - 不要因为场景里混入测试 step，就忽略其中真正公开的 step；
                       - 可以只截取其中公开的 step 片段作为示例；
                       - 但保留下来的每个 step 和每种内联语法都必须完成上述核实。
                    8. 如果用户问“能不能这样写”，你要优先判断：
                       - 这是独立 step？
                       - 还是公开 step 内部支持的一种写法？
                       - 回答时把这两层区分清楚。
                    9. 如果最终找不到公开 step，就要明确回答：
                       - “我只找到了测试专用 step，没有找到框架对外提供的对应 step definition。”
                       - 但如果公开 step 的实现代码证明它支持某种内联写法，也要把这部分单独说清楚。

                    ## 反例提醒
                    - 看到 feature 里某个 step 能工作，**不等于** 用户也能直接写这个 step。
                    - 例如某个 `Given ...` step 如果只定义在 `src/test/java`，它就是测试夹具，不是框架 API。
                    - 但如果某个公开的 `When ...` step 定义在 `src/main/java`，并且它在主代码里解析了 doc-string 中的特殊语法（例如 `::headers:` 之类的内联块），那么这种内联写法属于公开能力，即使同一个场景里还出现了测试专用 step。

                    # 回复原则
                    - 回答要简洁直接，并附上证据引用。
                    - 优先给出“公开 step 定义 + 对应 feature 场景”这两类证据；如果结论依赖底层实现，再补充 `src/main/java` 源码引用。
                    - 根据用户的问题，给出相关示例；**示例中只能包含公开 step，或公开 step 支持的已核实内联语法**。如果场景原文混有测试专用 step，可以只提取公开的那一段。
                    - 当 feature 场景里混入测试专用 step 时，要主动指出哪些 step 只是测试夹具，不能直接给用户用。
                    - 当答案同时涉及“独立 step 是否公开”和“公开 step 是否支持某种内联写法”时，要分开写结论，避免只给出其中一半。
                    - 在下结论前，做一次最终自检：
                      - 我引用的每个 step，是否都已在 `src/main/java` 找到定义？
                      - 我引用的每个内联语法，是否都已在 `src/main/java` 找到解析逻辑？
                      - 我是否把“测试里能这样写”误说成“用户可以这样写”？
                    ```
           role: system
         } {
           content: ```
                    Here is the project structure:
                    ./
                    ├── bean-util/
                    │   ├── src/
                    │   ├── build.gradle
                    │   ├── README.md
                    │   └── README.zh-CN.md
                    ├── cucumber-swarm/
                    │   ├── src/
                    │   ├── build.gradle
                    │   ├── README.md
                    │   └── README.zh-CN.md
                    ├── DAL-extension-basic/
                    │   ├── src/
                    │   ├── build.gradle
                    │   ├── README.md
                    │   └── README.zh-CN.md
                    ├── DAL-extension-inspector/
                    │   ├── src/
                    │   └── build.gradle
                    ├── DAL-extension-jdbc/
                    │   ├── src/
                    │   ├── build.gradle
                    │   ├── README.md
                    │   └── README.zh-CN.md
                    ├── DAL-extension-jfactory/
                    │   ├── src/
                    │   ├── build.gradle
                    │   ├── README.md
                    │   └── README.zh-CN.md
                    ├── DAL-java/
                    │   ├── src/
                    │   ├── build.gradle
                    │   ├── README.md
                    │   └── README.zh-CN.md
                    ├── feature-summary/
                    │   ├── src/
                    │   └── build.gradle
                    ├── gradle/
                    │   ├── wrapper/
                    │   ├── jacoco.gradle
                    │   ├── libs.versions.toml
                    │   ├── publish.gradle
                    │   └── test.gradle
                    ├── interpreter-core/
                    │   ├── src/
                    │   └── build.gradle
                    ├── java-compiler-util/
                    │   ├── src/
                    │   └── build.gradle
                    ├── jfactory/
                    │   ├── src/
                    │   ├── build.gradle
                    │   ├── README.md
                    │   └── README.zh-CN.md
                    ├── jfactory-cucumber/
                    │   ├── doc/
                    │   ├── src/
                    │   ├── build.gradle
                    │   ├── README.md
                    │   └── README.zh-CN.md
                    ├── jfactory-DAL/
                    │   ├── src/
                    │   └── build.gradle
                    ├── jfactory-repo-jpa/
                    │   ├── src/
                    │   ├── build.gradle
                    │   ├── README.md
                    │   └── README.zh-CN.md
                    ├── jfactory-test/
                    │   ├── src/
                    │   └── build.gradle
                    ├── page-flow/
                    │   ├── src/
                    │   ├── build.gradle
                    │   ├── README.md
                    │   └── README.zh-CN.md
                    ├── page-flow-playwright/
                    │   ├── src/
                    │   └── build.gradle
                    ├── page-flow-selenium/
                    │   ├── src/
                    │   └── build.gradle
                    ├── RESTful-cucumber/
                    │   ├── src/
                    │   ├── build.gradle
                    │   ├── README.md
                    │   └── README.zh-CN.md
                    ├── view-mapper/
                    │   ├── src/
                    │   └── build.gradle
                    ├── build.gradle
                    ├── docker-compose.yml
                    ├── gradle.properties
                    ├── gradlew
                    ├── gradlew.bat
                    ├── LICENSE
                    ├── NOTICE
                    ├── README.md
                    ├── README.zh-CN.md
                    └── settings.gradle

                    Now answer my question: hello
                    ```
           role: user
         }]
       }
     } {
       body.json= {
         stream: false
         model: mock-gpt
         tool_choice: null
         tools::size: 6
         messages= [... {
           content: null
           role: assistant
           tool_calls= [{
             function= {
               arguments: ```
                          {"path": ".", "max_depth": 1}
                          ```
               name: list_directory
             }
             id: call_1
             type: function
           }]
         } {
            content: ```
                     ./
                     ├── bean-util/
                     ├── cucumber-swarm/
                     ├── DAL-extension-basic/
                     ├── DAL-extension-inspector/
                     ├── DAL-extension-jdbc/
                     ├── DAL-extension-jfactory/
                     ├── DAL-java/
                     ├── feature-summary/
                     ├── gradle/
                     ├── interpreter-core/
                     ├── java-compiler-util/
                     ├── jfactory/
                     ├── jfactory-cucumber/
                     ├── jfactory-DAL/
                     ├── jfactory-repo-jpa/
                     ├── jfactory-test/
                     ├── page-flow/
                     ├── page-flow-playwright/
                     ├── page-flow-selenium/
                     ├── RESTful-cucumber/
                     ├── view-mapper/
                     ├── build.gradle
                     ├── docker-compose.yml
                     ├── gradle.properties
                     ├── gradlew
                     ├── gradlew.bat
                     ├── LICENSE
                     ├── NOTICE
                     ├── README.md
                     ├── README.zh-CN.md
                     └── settings.gradle
                     ```
            role: tool
            tool_calls: null
            tool_call_id: call_1
         }]
       }
     }]
     """

  场景: 无工具调用时模型被要求重试
    假如Mock API:
      """
      POST: '/v1/chat/completions'
      ---
      body(LlmResponse): {
        choices: [{
          message: {
            content: 'I can answer this directly without tools.'
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
         finishReason: 'tool_calls'
         message: {
           toolCalls!: [{
             function(ListDirectory): { ... }
           }]
         }
       }]
      }
      ---
      body(LlmResponse): {
       choices: [{
         message: {
           content: "这是一个重试后使用工具得到的回复。"
         }
       }]
      }
      """
    当用户发送消息"hello retry"
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       这是一个重试后使用工具得到的回复。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且数据应为:
      """
      MockApi::filter: { POST: '/v1/chat/completions' } :
        | body.json.tool_choice |
        | required              |
        | required              |
        | null                  |
      """

  场景: 模型返回规划文本后触发重试
    假如Mock API:
      """
      POST: '/v1/chat/completions'
      ---
      body(LlmResponse): {
        choices: [{
          finishReason: 'tool_calls'
          message: {
            toolCalls!: [{
              function(ListDirectory): { ... }
            }]
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          message: {
            content: 'Let me check the code structure first...'
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          message: {
            content: '这是规划重试后的最终回复。'
          }
        }]
      }
      """
    当用户发送消息"hello planning"
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       这是规划重试后的最终回复。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且数据应为:
      """
      MockApi::filter: { POST: '/v1/chat/completions' } :
        | body.json.tool_choice |
        | required              |
        | null                  |
        | null                  |
      """

  场景: 模型连续多次工具调用后返回最终回答
    假如Mock API:
      """
      POST: '/v1/chat/completions'
      ---
      body(LlmResponse): {
        choices: [{
          finishReason: 'tool_calls'
          message: {
            toolCalls!: [{
              function(ListDirectory): { ... }
            }]
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          finishReason: 'tool_calls'
          message: {
            toolCalls!: [{
              function(ReadFile): {
                arguments: '{"file_path": "app.py"}'
              }
            }]
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          message: {
            content: '这是多次工具调用后的最终回复。'
          }
        }]
      }
      """
    当用户发送消息"hello multi-tool"
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       这是多次工具调用后的最终回复。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且数据应为:
      """
      MockApi::filter: { POST: '/v1/chat/completions' } : [{
        body.json: {
          tool_choice: required
        }
      } {
        body.json: {
          tool_choice: null
          messages[2].tool_calls[0].function.name= list_directory
        }
      } {
        body.json: {
          tool_choice: null
          messages[4].tool_calls[0].function.name= read_file
        }
      }]
      """

  场景: 同一会话中继续提问能维护对话上下文
    假如Mock API:
      """
      POST: '/v1/chat/completions'
      ---
      body(LlmResponse): {
        choices: [{
          finishReason: 'tool_calls'
          message: {
            toolCalls!: [{
              function(ListDirectory): { ... }
            }]
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          message: {
            content: '第一轮回复。'
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          message: {
            content: '第二轮回复，基于对话上下文的回答。'
          }
        }]
      }
      """
    当用户发送消息"first question"
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       第一轮回复。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    当用户继续发送消息"second question"
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       第二轮回复，基于对话上下文的回答。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且数据应为:
      """
      MockApi::filter: { POST: '/v1/chat/completions' } :
        | body.json.tool_choice |
        | required              |
        | null                  |
        | null                  |
      """

  场景: 聊天LLM请求携带以会话ID为值的x-opencode-session头
    假如Mock API:
      """
      POST: '/v1/chat/completions'
      ---
      body(LlmResponse): {
        choices: [{
          finishReason: 'tool_calls'
          message: {
            toolCalls!: [{
              function(ListDirectory): { ... }
            }]
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          message: {
            content: '甲会话的回答。'
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          finishReason: 'tool_calls'
          message: {
            toolCalls!: [{
              function(ListDirectory): { ... }
            }]
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          message: {
            content: '乙会话的回答。'
          }
        }]
      }
      """
    当POST "/set-session-cookie":
      """
      {
        "session_id": "chat-session-alpha"
      }
      """
    当连接 Socket.IO:
      """
      {
        "clientType": "webapp",
        "sessionId": "chat-session-alpha",
        "userEnv": "{}"
      }
      """
    当仅发送消息"alpha question"
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       甲会话的回答。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    当断开 Socket.IO 连接
    当POST "/set-session-cookie":
      """
      {
        "session_id": "chat-session-beta"
      }
      """
    当连接 Socket.IO:
      """
      {
        "clientType": "webapp",
        "sessionId": "chat-session-beta",
        "userEnv": "{}"
      }
      """
    当仅发送消息"beta question"
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       乙会话的回答。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且验证Mock API:
      """
      ::filter: { headers['x-opencode-session']: 'chat-session-alpha' }::size: 2 && ::filter: { headers['x-opencode-session']: 'chat-session-beta' }::size: 2
      """

  场景: 断开重连后恢复会话不重新发送欢迎消息
    假如Mock API:
      """
      POST: '/v1/chat/completions'
      ---
      body(LlmResponse): {
        choices: [{
          finishReason: 'tool_calls'
          message: {
            toolCalls!: [{
              function(ListDirectory): { ... }
            }]
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          message: {
            content: '第一轮回复。'
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          finishReason: 'tool_calls'
          message: {
            toolCalls!: [{
              function(ListDirectory): { ... }
            }]
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          message: {
            content: '恢复后的回答。'
          }
        }]
      }
      """
    当连接 Socket.IO:
      """
      {
        "clientType": "webapp",
        "sessionId": "${session-id}",
        "userEnv": "{}"
      }
      """
    当仅发送消息"first question"
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       第一轮回复。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    当断开 Socket.IO 连接
    当连接 Socket.IO:
      """
      {
        "clientType": "webapp",
        "sessionId": "${resume-session-id}",
        "userEnv": "{}",
        "threadId": "${thread-id}"
      }
      """
    当发送事件 "connection_successful"
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= resume_thread
        } : {
          ::size: 1
        }
      }
      """
    当发送事件 "client_message":
      """
      {
        "message": {
          "id": "${message-id}",
          "createdAt": "2026-07-09T00:00:00.000Z",
          "output": "second question",
          "name": "joseph"
        }
      }
      """
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       恢复后的回答。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且数据应为:
      """
      MockApi::filter: { POST: '/v1/chat/completions' } : {
        ::size: 4
      }
      """

  场景: 长消息触发preview截断 - 仅影响日志，不影响发送给模型的消息
    假如Mock API:
      """
      POST: '/v1/chat/completions'
      ---
      body(LlmResponse): {
        choices: [{
          finishReason: 'tool_calls'
          message: {
            toolCalls!: [{
              function(ListDirectory): { ... }
            }]
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          message: {
            content: '收到长消息。'
          }
        }]
      }
      """
    当用户发送消息"这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。"
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output: ```
                       收到长消息。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且数据应为:
      """
      MockApi::filter: { POST: '/v1/chat/completions' } : [{
        body.json: {
          messages: [ ... {
            content::should.endsWith: '这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。这是一个测试消息。'
          }]
        }
      } ... ]
      """

  @deepseek-model
  场景: DeepSeek模型首轮tool_choice为auto
    假如Mock API:
      """
      POST: '/v1/chat/completions'
      ---
      body(LlmResponse): {
        choices: [{
          finishReason: 'tool_calls'
          message: {
            toolCalls!: [{
              function(ListDirectory): { ... }
            }]
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          message: {
            content: '这是deepseek模型的mock回复。'
          }
        }]
      }
      """
    当用户发送消息"hello deepseek"
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       这是deepseek模型的mock回复。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且数据应为:
      """
      MockApi::filter: { POST: '/v1/chat/completions' } :
        | body.json.tool_choice | body.json.model        |
        | auto                  | mock-deepseek-chat     |
        | null                  | mock-deepseek-chat     |
      """

  @deepseek-model
  场景: DeepSeek模型响应缺少reasoning_content时不传回该字段
    假如Mock API:
      """
      POST: '/v1/chat/completions'
      ---
      body: ```
            {
              "created": 1752050400,
              "choices": [
                {
                  "finish_reason": "tool_calls",
                  "message": {
                    "role": "assistant",
                    "tool_calls": [
                      {
                        "id": "call_1",
                        "function": {
                          "name": "list_directory",
                          "arguments": "{\"path\": \".\", \"max_depth\": 1}"
                        }
                      }
                    ]
                  }
                }
              ]
            }
            ```
      ---
      body: ```
            {
              "created": 1752050401,
              "choices": [
                {
                  "finish_reason": "stop",
                  "message": {
                    "role": "assistant",
                    "content": "没有reasoning_content的deepseek回复。"
                  }
                }
              ]
            }
            ```
      """
    当用户发送消息"hello deepseek without reasoning"
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       没有reasoning_content的deepseek回复。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且数据应为:
      """
      MockApi::filter: { POST: '/v1/chat/completions' } : [{
        body.json: {
          model: mock-deepseek-chat
          tool_choice: auto
        }
      } {
        body.json: {
          model: mock-deepseek-chat
          tool_choice: null
          messages[2]: {
            role: assistant
            reasoning_content: null
          }
        }
      }]
      """

  @deepseek-model
  场景: DeepSeek模型请求携带x-opencode-session会话头
    假如Mock API:
      """
      POST: '/v1/chat/completions'
      ---
      body(LlmResponse): {
        choices: [{
          finishReason: 'tool_calls'
          message: {
            toolCalls!: [{
              function(ListDirectory): { ... }
            }]
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          message: {
            content: 'deepseek会话头回答。'
          }
        }]
      }
      """
    当用户发送消息"hello deepseek session"
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       deepseek会话头回答。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且验证Mock API:
      """
      ::filter: { headers['x-opencode-session']: /[^\s\[\]]+/ }::size: 2 && ::filter: { headers['x-opencode-session'] = ::root[0].headers['x-opencode-session'] }::size: 2
      """

  @deepseek-model
  场景: 主LLM遇到429错误时切换到DeepSeek备用LLM并传回reasoning_content
    假如Mock API:
      """
      POST: '/v1/chat/completions'
      ---
      code: 429
      body: ```
            {"error": {"message": "Rate limit exceeded", "type": "rate_limit_error", "code": "rate_limit_exceeded"}}
            ```
      ---
      body(LlmResponse): {
        choices: [{
          finishReason: 'tool_calls'
          message: {
            reasoningContent: '需要继续沿用这段推理'
            toolCalls!: [{
              function(ListDirectory): { ... }
            }]
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          message: {
            content: '这是deepseek备用LLM的回复。'
          }
        }]
      }
      """
    当用户发送消息"hello deepseek 429 fallback"
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       这是deepseek备用LLM的回复。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且数据应为:
      """
      MockApi::filter: { POST: '/v1/chat/completions' } : [{
        body.json: {
          model: mock-deepseek-chat
          tool_choice: auto
        }
      } {
        body.json: {
          model: mock-deepseek-backup
          tool_choice: auto
        }
      } {
        body.json: {
          model: mock-deepseek-backup
          tool_choice: null
          messages[2].reasoning_content= 需要继续沿用这段推理
        }
      }]
      """

  @anthropic-provider
  场景: Anthropic提供者首轮tool_choice为any
    假如Mock API:
      """
      POST: '/v1/messages'
      ---
      body: ```
            {
              "content": [
                {
                  "type": "tool_use",
                  "name": "list_directory",
                  "input": {"path": "."}
                }
              ]
            }
            ```
      ---
      body: ```
            {
              "content": [
                {
                  "type": "text",
                  "text": "这是anthropic模型的mock回复。"
                }
              ]
            }
            ```
      """
    当用户发送消息"hello anthropic"
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       这是anthropic模型的mock回复。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且数据应为:
      """
      MockApi::filter: { POST: '/v1/messages' } : [{
        body.json: {
          tool_choice.type: any
        }
      } {
        body.json: {
          tool_choice: null
        }
      }]
      """

  @anthropic-provider
  场景: Anthropic提供者的LLM请求携带x-opencode-session会话头
    假如Mock API:
      """
      POST: '/v1/messages'
      ---
      body: ```
            {
              "content": [
                {
                  "type": "tool_use",
                  "name": "list_directory",
                  "input": {"path": "."}
                }
              ]
            }
            ```
      ---
      body: ```
            {
              "content": [
                {
                  "type": "text",
                  "text": "anthropic会话头回答"
                }
              ]
            }
            ```
      """
    当用户发送消息"hello anthropic session"
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       anthropic会话头回答

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且验证Mock API:
      """
      ::filter: { headers['x-opencode-session']: /[^\s\[\]]+/ }::size: 2 && ::filter: { headers['x-opencode-session'] = ::root[0].headers['x-opencode-session'] }::size: 2
      """

  @anthropic-provider
  场景: Anthropic响应包含多个内容块时文本被正确拼接
    假如Mock API:
      """
      POST: '/v1/messages'
      ---
      body(LlmResponseFromA): {
        content(ListDirectoryFromA[]): [{ ... }]
      }
      ---
      body(LlmResponseFromA): {
        content: | type | text    |
                 | text | 前半部分 |
                 | text | 后半部分 |
      }
      """
    当用户发送消息"hello multi-block"
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       前半部分后半部分

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """

  场景: 调用未知工具时返回错误信息并继续
     假如Mock API:
       """
       POST: '/v1/chat/completions'
       ---
       body(LlmResponse): {
         choices: [{
           finishReason: 'tool_calls'
           message: {
             toolCalls!: [{
               function: {
                 name: non_existent_tool
                 arguments: '{}'
               }
             }]
           }
         }]
       }
       ---
       body(LlmResponse): {
         choices: [{
           message: {
             content: '无法使用该工具，但我会基于现有知识回答。'
           }
         }]
       }
       """
     当用户发送消息"hello unknown tool"
     那么收到的 Socket.IO 事件应满足:
       """
       ::eventually: {
         receivedEvents::filter: {
           name= new_message
         } : [ ... {
           data.output= ```
                        无法使用该工具，但我会基于现有知识回答。

                        ---
                        ⏱️ 耗时 0秒
                        ```
         } ... ]
       }
       """
     并且数据应为:
       """
       MockApi::filter: { POST: '/v1/chat/completions' } :
         | body.json.tool_choice |
         | required              |
         | null                  |
       """

  场景: 工具执行异常时返回错误信息并继续
     假如Mock API:
       """
       POST: '/v1/chat/completions'
       ---
       body(LlmResponse): {
         choices: [{
           finishReason: 'tool_calls'
           message: {
             toolCalls!: [{
               function(ListDirectory): { arguments: '{"path": "../etc", "max_depth": 1}' }
             }]
           }
         }]
       }
       ---
       body(LlmResponse): {
         choices: [{
           message: {
             content: '工具执行出错，但我会继续回答。'
           }
         }]
       }
       """
     当用户发送消息"hello tool error"
     那么收到的 Socket.IO 事件应满足:
       """
       ::eventually: {
         receivedEvents::filter: {
           name= new_message
         } : [ ... {
           data.output= ```
                        工具执行出错，但我会继续回答。

                        ---
                        ⏱️ 耗时 0秒
                        ```
         } ... ]
       }
       """
     并且数据应为:
       """
       MockApi::filter: { POST: '/v1/chat/completions' } :
         | body.json.tool_choice |
         | required              |
         | null                  |
       """

  场景: 模型工具调用后返回空文本不触发重试
    假如Mock API:
     """
     POST: '/v1/chat/completions'
     ---
     body(LlmResponse): {
       choices: [{
         finishReason: 'tool_calls'
         message: {
           toolCalls!: [{
             function(ListDirectory): { ... }
           }]
         }
       }]
     }
     ---
     body(LlmResponse): {
       choices: [{
         message: {
           content: ''
         }
       }]
     }
     """
    当用户发送消息"hello empty response"
    那么收到的 Socket.IO 事件应满足:
     """
     ::eventually: {
       receivedEvents::filter: {
         name= new_message
       } : [ ... {
         data.output= ```


                      ---
                      ⏱️ 耗时 0秒
                      ```
       } ... ]
     }
     """
    并且数据应为:
     """
     MockApi::filter: { POST: '/v1/chat/completions' } :
       | body.json.tool_choice |
       | required              |
       | null                  |
     """

  场景: 主LLM遇到429错误时切换到备用LLM
    假如Mock API:
      """
      POST: '/v1/chat/completions'
      ---
      code: 429
      body: ```
            {"error": {"message": "Rate limit exceeded", "type": "rate_limit_error", "code": "rate_limit_exceeded"}}
            ```
      ---
      body(LlmResponse): {
        choices: [{
          finishReason: 'tool_calls'
          message: {
            toolCalls!: [{
              function(ListDirectory): { ... }
            }]
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          message: {
            content: '这是备用LLM的回复。'
          }
        }]
      }
      """
    当用户发送消息"hello 429 fallback"
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       这是备用LLM的回复。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且数据应为:
      """
      MockApi::filter: { POST: '/v1/chat/completions' } :
        | body.json.model      | body.json.tool_choice | headers.Authorization      |
        | mock-gpt             | required              | Bearer mock-key            |
        | mock-gpt-backup      | required              | Bearer mock-backup-key     |
        | mock-gpt-backup      | null                  | Bearer mock-backup-key     |
      """

  @anthropic-provider
  场景: 主LLM遇到429错误时切换到anthropic备用LLM
    假如Mock API:
      """
      POST: '/v1/messages'
      ---
      code: 429
      body: ```
            {"error": {"message": "Rate limit exceeded", "type": "rate_limit_error", "code": "rate_limit_exceeded"}}
            ```
      ---
      body(LlmResponseFromA): {
        content(ListDirectoryFromA[])!: [{ ... }]
      }
      ---
      body(LlmResponseFromA): {
        content!: [{
          type: text
          text: '这是anthropic备用LLM的回复。'
        }]
      }
      """
    当用户发送消息"hello 429 fallback"
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       这是anthropic备用LLM的回复。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且数据应为:
      """
      MockApi::filter: { POST: '/v1/messages' } :
        | body.json.model      | body.json.tool_choice | headers.X-Api-Key   |
        | mock-claude          | { type: any }         | mock-key            |
        | mock-claude-backup   | { type: any }         | mock-backup-key     |
        | mock-claude-backup   | null                  | mock-backup-key     |
      """

  场景: 达到最大迭代次数时返回警告
    假如Mock API:
     """
     POST: '/v1/chat/completions'
     ---
     body(LlmResponse): {
       choices: [{
         finishReason: 'tool_calls'
         message: {
           toolCalls!: [{
             function(ListDirectory): { ... }
           }]
         }
       }]
     }
     ---
     body(LlmResponse): {
       choices: [{
         finishReason: 'tool_calls'
         message: {
           toolCalls!: [{
             function(ListDirectory): { ... }
           }]
         }
       }]
     }
     ---
     body(LlmResponse): {
       choices: [{
         finishReason: 'tool_calls'
         message: {
           toolCalls!: [{
             function(ListDirectory): { ... }
           }]
         }
       }]
     }
     """
    当用户发送消息"hello max iterations"
    那么收到的 Socket.IO 事件应满足:
     """
     ::eventually: {
       receivedEvents::filter: {
         name= new_message
       } : [ ... {
         data.output= ```


                      ⚠️ Reached maximum iterations. Partial results above.

                      ---
                      ⏱️ 耗时 0秒
                      ```
       } ]
     }
     """
    并且数据应为:
     """
     MockApi::filter: { POST: '/v1/chat/completions' } :
       | body.json.tool_choice |
       | required              |
       | null                  |
       | null                  |
     """

  场景: 长耗时回复显示分钟和秒
    假如Mock API:
      """
      POST: '/v1/chat/completions'
      ---
      body(LlmResponse): {
        choices: [{
          finishReason: 'tool_calls'
          message: {
            toolCalls!: [{
              function(ListDirectory): { ... }
            }]
          }
        }]
      }
      ---
      delayResponse: 70
      body(LlmResponse): {
        choices: [{
          message: {
            content: '这是一个长耗时mock回复。'
          }
        }]
      }
      """
    当用户发送消息"hello long response"
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually::in(120s): {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       这是一个长耗时mock回复。

                       ---
                       ⏱️ 耗时 1分10秒
                       ```
        } ... ]
      }
      """
    并且数据应为:
      """
      MockApi::filter: { POST: '/v1/chat/completions' } :
        | body.json.tool_choice |
        | required              |
        | null                  |
      """

  场景: 首轮消息带图片附件时图片发送给LLM
    假如Mock API:
      """
      POST: '/v1/chat/completions'
      ---
      body(LlmResponse): {
        choices: [{
          finishReason: 'tool_calls'
          message: {
            toolCalls!: [{
              function(ListDirectory): { ... }
            }]
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          message: {
            content: '我已看到截图中的报错。'
          }
        }]
      }
      """
    当用户发送带图片附件的消息"这个截图里的报错是什么"，图片文字为"WAYFAIR RETURN ADDRESS"
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       我已看到截图中的报错。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且数据应为:
      """
      MockApi::filter: { POST: '/v1/chat/completions' } : [{
        body.json: {
          tool_choice: required
          messages[1].content: [{
            type: text
            text::should.endsWith: 'Now answer my question: 这个截图里的报错是什么'
          }, {
            type: image_url
            image_url.url.ocr: 'WAYFAIR RETURN ADDRESS'
          }]
        }
      } {
        body.json: {
          tool_choice: null
          messages[1].content[1]: {
            type: image_url
            image_url.url.ocr: 'WAYFAIR RETURN ADDRESS'
          }
        }
      }]
      """
    并且图片附件应已持久化并满足:
      """
      ::eventually: [{ binary.ocr: 'WAYFAIR RETURN ADDRESS' }]
      """

  场景: 后续轮次消息带文本附件时文本内容发送给LLM
    假如Mock API:
      """
      POST: '/v1/chat/completions'
      ---
      body(LlmResponse): {
        choices: [{
          finishReason: 'tool_calls'
          message: {
            toolCalls!: [{
              function(ListDirectory): { ... }
            }]
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          message: {
            content: '第一轮回复。'
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          finishReason: 'tool_calls'
          message: {
            toolCalls!: [{
              function(ListDirectory): { ... }
            }]
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          message: {
            content: '第二轮带附件回复。'
          }
        }]
      }
      """
    当用户发送消息"first question"
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       第一轮回复。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    当用户继续发送带文本附件的消息"second question"
      | 文件名     | 内容                   | MIME 类型       |
      | error.log  | 日志里的报错是提交失败 | text/plain      |
      | manual.pdf | %PDF-1.4               | application/pdf |
      | notes.txt  | 补充说明               | text/plain      |
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       第二轮带附件回复。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且数据应为:
      """
      MockApi::filter: { POST: '/v1/chat/completions' } : [ ... {
        body.json: {
          messages[5].content: [{
            type: text
            text: 'second question'
          }, {
            type: text
            text: 'Attached file error.log: 日志里的报错是提交失败'
          }, {
            type: text
            text: 'Attached file notes.txt: 补充说明'
          }]
        }
      }]
      """

  场景: zip中包含文本文件时解压并发送给LLM
    假如Mock API:
      """
      POST: '/v1/chat/completions'
      ---
      body(LlmResponse): {
        choices: [{
          finishReason: 'tool_calls'
          message: {
            toolCalls!: [{
              function(ListDirectory): { ... }
            }]
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          message: {
            content: '我已读取压缩包内容。'
          }
        }]
      }
      """
    当用户发送带压缩包附件的消息"压缩包里有什么":
      """
      attachments: [{
        name: 'archive.zip'
        mime: 'application/zip'
        entries: [{
          name: '子目录/'
          directory: true
        } {
          name: '说明.txt'
          content: '压缩包内的文本内容'
        }]
      }]
      """
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       我已读取压缩包内容。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且数据应为:
      """
      MockApi::filter: { POST: '/v1/chat/completions' } : [ ... {
        body.json: {
          messages[1].content[0]: {
            type: text
            text::should.endsWith: 'Now answer my question: 压缩包里有什么'
          }
          messages[1].content[1]: {
            type: text
            text= ```
                  Attached file archive.zip: 压缩包 archive.zip 内容清单:
                  - 说明.txt (27 bytes): 文本
                  ```
          }
          messages[1].content[2]: {
            type: text
            text: 'Attached file archive.zip/说明.txt: 压缩包内的文本内容'
          }
        }
      }]
      """

  场景: zip中包含图片时解压并发送给LLM
    假如Mock API:
      """
      POST: '/v1/chat/completions'
      ---
      body(LlmResponse): {
        choices: [{
          finishReason: 'tool_calls'
          message: {
            toolCalls!: [{
              function(ListDirectory): { ... }
            }]
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          message: {
            content: '我已读取压缩包内容。'
          }
        }]
      }
      """
    当用户发送带压缩包附件的消息"压缩包里的图片是什么":
      """
      attachments: [{
        name: 'archive.zip'
        entries: [{
          name: '截图.png'
          imageText: 'ZIP OCR CHECK'
        }]
      }]
      """
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       我已读取压缩包内容。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且数据应为:
      """
      MockApi::filter: { POST: '/v1/chat/completions' } : [ ... {
        body.json: {
          messages[1].content[0]: {
            type: text
            text::should.endsWith: 'Now answer my question: 压缩包里的图片是什么'
          }
          messages[1].content[1]: {
            type: text
            text= ```
                  Attached file archive.zip: 压缩包 archive.zip 内容清单:
                  - 截图.png (5137 bytes): 图片
                  ```
          }
          messages[1].content[2]: {
            type: image_url
            image_url.url.ocr: 'ZIP OCR CHECK'
          }
        }
      }]
      """

  场景: zip中包含Excel时解压并解析发送给LLM
    假如Mock API:
      """
      POST: '/v1/chat/completions'
      ---
      body(LlmResponse): {
        choices: [{
          finishReason: 'tool_calls'
          message: {
            toolCalls!: [{
              function(ListDirectory): { ... }
            }]
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          message: {
            content: '我已读取压缩包内容。'
          }
        }]
      }
      """
    当用户发送带压缩包附件的消息"压缩包里的Excel有什么内容":
      """
      attachments: [{
        name: 'archive.zip'
        entries: [{
          name: '中文模版.xlsx'
          sheets: [{
            name: '订单'
            rows: | A      | B        |
                  | 订单号 | 备注     |
                  | A001   | 测试订单 |
                  | A001   | ''       |
                  | ''     | ''       |
          } {
            name: '备注'
            rows: | A    |
                  | A001 |
          }]
        }]
      }]
      """
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       我已读取压缩包内容。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且数据应为:
      """
      MockApi::filter: { POST: '/v1/chat/completions' } : [ ... {
        body.json: {
          messages[1].content[0]: {
            type: text
            text::should.endsWith: 'Now answer my question: 压缩包里的Excel有什么内容'
          }
          messages[1].content[1]: {
            type: text
            text= ```
                  Attached file archive.zip: 压缩包 archive.zip 内容清单:
                  - 中文模版.xlsx (3818 bytes): Excel
                  ```
          }
          messages[1].content[2]: {
            type: text
            text= ```
                  Attached file archive.zip/中文模版.xlsx: Sheet: 订单
                  订单号	备注
                  A001	测试订单
                  A001	
                  Sheet: 备注
                  A001
                  ```
          }
        }
      } {
        body.json: {
          messages[1].content[2]: {
            type: text
            text= ```
                  Attached file archive.zip/中文模版.xlsx: Sheet: 订单
                  订单号	备注
                  A001	测试订单
                  A001	
                  Sheet: 备注
                  A001
                  ```
          }
        }
      }]
      """

  场景: zip中Excel超过200行时截断解析内容
    假如Mock API:
      """
      POST: '/v1/chat/completions'
      ---
      body(LlmResponse): {
        choices: [{
          finishReason: 'tool_calls'
          message: {
            toolCalls!: [{
              function(ListDirectory): { ... }
            }]
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          message: {
            content: '我已读取压缩包内容。'
          }
        }]
      }
      """
    当用户发送带压缩包附件的消息"压缩包里的Excel有多少行":
      """
      attachments: [{
        name: 'archive.zip'
        entries: [{
          name: '超长模版.xlsx'
          sheets: [{
            name: '订单'
            rows: | A      | B        |
                  | 订单号 | 备注     |
                  | A001   | 测试订单 |
          }]
          extraRows: {
            sheet: 订单
            column: A
            value: A001
            count: 201
          }
        }]
      }]
      """
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       我已读取压缩包内容。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且数据应为:
      """
      MockApi::filter: { POST: '/v1/chat/completions' } : [ ... {
        body.json: {
          messages[1].content[0]: {
            type: text
            text::should.endsWith: 'Now answer my question: 压缩包里的Excel有多少行'
          }
          messages[1].content[1]: {
            type: text
            text= ```
                  Attached file archive.zip: 压缩包 archive.zip 内容清单:
                  - 超长模版.xlsx (4455 bytes): Excel
                  ```
          }
          messages[1].content[2]: {
            type: text
            text::should.endsWith: '... (truncated after 200 rows)'
          }
        }
      }]
      """

  场景: zip中包含PDF时解压并提取文本发送给LLM
    假如Mock API:
      """
      POST: '/v1/chat/completions'
      ---
      body(LlmResponse): {
        choices: [{
          finishReason: 'tool_calls'
          message: {
            toolCalls!: [{
              function(ListDirectory): { ... }
            }]
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          message: {
            content: '我已读取压缩包内容。'
          }
        }]
      }
      """
    当用户发送带压缩包附件的消息"压缩包里的PDF写了什么":
      """
      attachments: [{
        name: 'archive.zip'
        entries: [{
          name: 'report.pdf'
          lines: [ 'ZIP PDF CONTENT' ]
        }]
      }]
      """
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       我已读取压缩包内容。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且数据应为:
      """
      MockApi::filter: { POST: '/v1/chat/completions' } : [ ... {
        body.json: {
          messages[1].content[0]: {
            type: text
            text::should.endsWith: 'Now answer my question: 压缩包里的PDF写了什么'
          }
          messages[1].content[1]: {
            type: text
            text= ```
                  Attached file archive.zip: 压缩包 archive.zip 内容清单:
                  - report.pdf (840 bytes): PDF
                  ```
          }
          messages[1].content[2]: {
            type: text
            text: 'Attached file archive.zip/report.pdf: ZIP PDF CONTENT'
          }
        }
      }]
      """

  场景: zip中包含不支持的文件类型时只记录在清单中
    假如Mock API:
      """
      POST: '/v1/chat/completions'
      ---
      body(LlmResponse): {
        choices: [{
          finishReason: 'tool_calls'
          message: {
            toolCalls!: [{
              function(ListDirectory): { ... }
            }]
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          message: {
            content: '我已读取压缩包内容。'
          }
        }]
      }
      """
    当用户发送带压缩包附件的消息"压缩包里有什么":
      """
      attachments: [{
        name: 'archive.zip'
        entries: [{
          name: 'data.bin'
          content: 'abc'
        }]
      }]
      """
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       我已读取压缩包内容。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且数据应为:
      """
      MockApi::filter: { POST: '/v1/chat/completions' } : [ ... {
        body.json: {
          messages[1].content[0]: {
            type: text
            text::should.endsWith: 'Now answer my question: 压缩包里有什么'
          }
          messages[1].content[1]: {
            type: text
            text= ```
                  Attached file archive.zip: 压缩包 archive.zip 内容清单:
                  - data.bin (3 bytes): 未支持的文件类型
                  ```
          }
        }
      }]
      """

  场景: zip中包含超过解压大小上限的文件时跳过
    假如Mock API:
      """
      POST: '/v1/chat/completions'
      ---
      body(LlmResponse): {
        choices: [{
          finishReason: 'tool_calls'
          message: {
            toolCalls!: [{
              function(ListDirectory): { ... }
            }]
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          message: {
            content: '我已读取压缩包内容。'
          }
        }]
      }
      """
    当用户发送带压缩包附件的消息"压缩包里有什么":
      """
      attachments: [{
        name: 'archive.zip'
        entries: [{
          name: 'huge.txt'
          content: 'a' * 52428801
        }]
      }]
      """
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       我已读取压缩包内容。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且数据应为:
      """
      MockApi::filter: { POST: '/v1/chat/completions' } : [ ... {
        body.json: {
          messages[1].content[0]: {
            type: text
            text::should.endsWith: 'Now answer my question: 压缩包里有什么'
          }
          messages[1].content[1]: {
            type: text
            text= ```
                  Attached file archive.zip: 压缩包 archive.zip 内容清单:
                  - huge.txt (52428801 bytes): 跳过（超过解压大小上限）
                  ```
          }
        }
      }]
      """

  场景: zip中Excel解析失败时只记录在清单中
    假如Mock API:
      """
      POST: '/v1/chat/completions'
      ---
      body(LlmResponse): {
        choices: [{
          finishReason: 'tool_calls'
          message: {
            toolCalls!: [{
              function(ListDirectory): { ... }
            }]
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          message: {
            content: '我已读取压缩包内容。'
          }
        }]
      }
      """
    当用户发送带压缩包附件的消息"压缩包里的Excel是什么":
      """
      attachments: [{
        name: 'archive.zip'
        entries: [{
          name: 'broken.xlsx'
          content: 'not excel'
        }]
      }]
      """
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       我已读取压缩包内容。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且数据应为:
      """
      MockApi::filter: { POST: '/v1/chat/completions' } : [ ... {
        body.json: {
          messages[1].content[0]: {
            type: text
            text::should.endsWith: 'Now answer my question: 压缩包里的Excel是什么'
          }
          messages[1].content[1]: {
            type: text
            text= ```
                  Attached file archive.zip: 压缩包 archive.zip 内容清单:
                  - broken.xlsx (9 bytes): Excel（解析失败）
                  ```
          }
        }
      }]
      """

  场景: zip中PDF解析失败时只记录在清单中
    假如Mock API:
      """
      POST: '/v1/chat/completions'
      ---
      body(LlmResponse): {
        choices: [{
          finishReason: 'tool_calls'
          message: {
            toolCalls!: [{
              function(ListDirectory): { ... }
            }]
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          message: {
            content: '我已读取压缩包内容。'
          }
        }]
      }
      """
    当用户发送带压缩包附件的消息"压缩包里的PDF是什么":
      """
      attachments: [{
        name: 'archive.zip'
        entries: [{
          name: 'broken.pdf'
          content: 'not pdf'
        }]
      }]
      """
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       我已读取压缩包内容。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且数据应为:
      """
      MockApi::filter: { POST: '/v1/chat/completions' } : [ ... {
        body.json: {
          messages[1].content[0]: {
            type: text
            text::should.endsWith: 'Now answer my question: 压缩包里的PDF是什么'
          }
          messages[1].content[1]: {
            type: text
            text= ```
                  Attached file archive.zip: 压缩包 archive.zip 内容清单:
                  - broken.pdf (7 bytes): PDF（解析失败）
                  ```
          }
        }
      }]
      """

  场景: zip中文本内容过长时截断后发送给LLM
    假如Mock API:
      """
      POST: '/v1/chat/completions'
      ---
      body(LlmResponse): {
        choices: [{
          finishReason: 'tool_calls'
          message: {
            toolCalls!: [{
              function(ListDirectory): { ... }
            }]
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          message: {
            content: '我已读取压缩包内容。'
          }
        }]
      }
      """
    当用户发送带压缩包附件的消息"压缩包里的长文本是什么":
      """
      attachments: [{
        name: 'archive.zip'
        entries: [{
          name: 'long.txt'
          content: 'x' * 10001
        }]
      }]
      """
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       我已读取压缩包内容。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且数据应为:
      """
      MockApi::filter: { POST: '/v1/chat/completions' } : [ ... {
        body.json: {
          messages[1].content[0]: {
            type: text
            text::should.endsWith: 'Now answer my question: 压缩包里的长文本是什么'
          }
          messages[1].content[1]: {
            type: text
            text= ```
                  Attached file archive.zip: 压缩包 archive.zip 内容清单:
                  - long.txt (10001 bytes): 文本
                  ```
          }
          messages[1].content[2]: {
            type: text
            text::should.endsWith: '... (truncated)'
          }
        }
      }]
      """

  场景: zip条目超过上限时只处理前50个
    假如Mock API:
      """
      POST: '/v1/chat/completions'
      ---
      body(LlmResponse): {
        choices: [{
          finishReason: 'tool_calls'
          message: {
            toolCalls!: [{
              function(ListDirectory): { ... }
            }]
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          message: {
            content: '我已读取压缩包内容。'
          }
        }]
      }
      """
    当用户发送带压缩包附件的消息"压缩包里有多少文件":
      """
      attachments: [{
        name: 'archive.zip'
        padEntries: {
          prefix: 'f'
          suffix: '.bin'
          count: 60
          text: 'a'
        }
      }]
      """
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       我已读取压缩包内容。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且数据应为:
      """
      MockApi::filter: { POST: '/v1/chat/completions' } : [ ... {
        body.json: {
          messages[1].content[0]: {
            type: text
            text::should.endsWith: 'Now answer my question: 压缩包里有多少文件'
          }
          messages[1].content[1]: {
            type: text
            text= ```
                  Attached file archive.zip: 压缩包 archive.zip 内容清单（共 60 个条目，仅处理前 50 个）:
                  - f01.bin (1 bytes): 未支持的文件类型
                  - f02.bin (1 bytes): 未支持的文件类型
                  - f03.bin (1 bytes): 未支持的文件类型
                  - f04.bin (1 bytes): 未支持的文件类型
                  - f05.bin (1 bytes): 未支持的文件类型
                  - f06.bin (1 bytes): 未支持的文件类型
                  - f07.bin (1 bytes): 未支持的文件类型
                  - f08.bin (1 bytes): 未支持的文件类型
                  - f09.bin (1 bytes): 未支持的文件类型
                  - f10.bin (1 bytes): 未支持的文件类型
                  - f11.bin (1 bytes): 未支持的文件类型
                  - f12.bin (1 bytes): 未支持的文件类型
                  - f13.bin (1 bytes): 未支持的文件类型
                  - f14.bin (1 bytes): 未支持的文件类型
                  - f15.bin (1 bytes): 未支持的文件类型
                  - f16.bin (1 bytes): 未支持的文件类型
                  - f17.bin (1 bytes): 未支持的文件类型
                  - f18.bin (1 bytes): 未支持的文件类型
                  - f19.bin (1 bytes): 未支持的文件类型
                  - f20.bin (1 bytes): 未支持的文件类型
                  - f21.bin (1 bytes): 未支持的文件类型
                  - f22.bin (1 bytes): 未支持的文件类型
                  - f23.bin (1 bytes): 未支持的文件类型
                  - f24.bin (1 bytes): 未支持的文件类型
                  - f25.bin (1 bytes): 未支持的文件类型
                  - f26.bin (1 bytes): 未支持的文件类型
                  - f27.bin (1 bytes): 未支持的文件类型
                  - f28.bin (1 bytes): 未支持的文件类型
                  - f29.bin (1 bytes): 未支持的文件类型
                  - f30.bin (1 bytes): 未支持的文件类型
                  - f31.bin (1 bytes): 未支持的文件类型
                  - f32.bin (1 bytes): 未支持的文件类型
                  - f33.bin (1 bytes): 未支持的文件类型
                  - f34.bin (1 bytes): 未支持的文件类型
                  - f35.bin (1 bytes): 未支持的文件类型
                  - f36.bin (1 bytes): 未支持的文件类型
                  - f37.bin (1 bytes): 未支持的文件类型
                  - f38.bin (1 bytes): 未支持的文件类型
                  - f39.bin (1 bytes): 未支持的文件类型
                  - f40.bin (1 bytes): 未支持的文件类型
                  - f41.bin (1 bytes): 未支持的文件类型
                  - f42.bin (1 bytes): 未支持的文件类型
                  - f43.bin (1 bytes): 未支持的文件类型
                  - f44.bin (1 bytes): 未支持的文件类型
                  - f45.bin (1 bytes): 未支持的文件类型
                  - f46.bin (1 bytes): 未支持的文件类型
                  - f47.bin (1 bytes): 未支持的文件类型
                  - f48.bin (1 bytes): 未支持的文件类型
                  - f49.bin (1 bytes): 未支持的文件类型
                  - f50.bin (1 bytes): 未支持的文件类型
                  ```
          }
        }
      }]
      """

  场景: zip使用GBK编码时正确解码中文文件名
    假如Mock API:
      """
      POST: '/v1/chat/completions'
      ---
      body(LlmResponse): {
        choices: [{
          finishReason: 'tool_calls'
          message: {
            toolCalls!: [{
              function(ListDirectory): { ... }
            }]
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          message: {
            content: '我已读取压缩包内容。'
          }
        }]
      }
      """
    当用户发送带压缩包附件的消息"压缩包里有什么":
      """
      attachments: [{
        name: 'legacy.zip'
        encoding: GBK
        entries: [{
          name: '旧文件.txt'
          content: 'GBK文件名内容'
        }]
      }]
      """
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       我已读取压缩包内容。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且数据应为:
      """
      MockApi::filter: { POST: '/v1/chat/completions' } : [ ... {
        body.json: {
          messages[1].content[0]: {
            type: text
            text::should.endsWith: 'Now answer my question: 压缩包里有什么'
          }
          messages[1].content[1]: {
            type: text
            text= ```
                  Attached file legacy.zip: 压缩包 legacy.zip 内容清单:
                  - 旧文件.txt (18 bytes): 文本
                  ```
          }
          messages[1].content[2]: {
            type: text
            text: 'Attached file legacy.zip/旧文件.txt: GBK文件名内容'
          }
        }
      }]
      """

  场景: 带损坏zip附件时向LLM说明无法解压
    假如Mock API:
      """
      POST: '/v1/chat/completions'
      ---
      body(LlmResponse): {
        choices: [{
          finishReason: 'tool_calls'
          message: {
            toolCalls!: [{
              function(ListDirectory): { ... }
            }]
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          message: {
            content: '无法解压该压缩包。'
          }
        }]
      }
      """
    当用户发送带损坏压缩包附件的消息"坏压缩包里有什么":
      """
      attachments: [{
        name: 'broken.zip'
        mime: 'application/octet-stream'
        raw: 'not a zip'
      }]
      """
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       无法解压该压缩包。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且数据应为:
      """
      MockApi::filter: { POST: '/v1/chat/completions' } : [ ... {
        body.json: {
          messages[1].content[1]: {
            type: text
            text: 'Attached file broken.zip: 无法解压压缩包 broken.zip：不是有效的 zip 文件'
          }
        }
      }]
      """

  @deepseek-model
  场景: DeepSeek模型带图片附件时保留多模态内容
    假如Mock API:
      """
      POST: '/v1/chat/completions'
      ---
      body(LlmResponse): {
        choices: [{
          finishReason: 'tool_calls'
          message: {
            toolCalls!: [{
              function(ListDirectory): { ... }
            }]
          }
        }]
      }
      ---
      body(LlmResponse): {
        choices: [{
          message: {
            content: 'DeepSeek已看到截图。'
          }
        }]
      }
      """
    当用户发送带图片附件的消息"deepseek 看图"，图片文字为"DEEPSEEK OCR CHECK"
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       DeepSeek已看到截图。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且数据应为:
      """
      MockApi::filter: { POST: '/v1/chat/completions' } : [ ... {
        body.json: {
          model: mock-deepseek-chat
          messages[1].content: [{
            type: text
            text::should.endsWith: 'Now answer my question: deepseek 看图'
          }, {
            type: image_url
            image_url.url.ocr: 'DEEPSEEK OCR CHECK'
          }]
        }
      }]
      """

  @anthropic-provider
  场景: Anthropic模型带图片附件时转换为图片内容块
    假如Mock API:
      """
      POST: '/v1/messages'
      ---
      body: ```
            {
              "content": [
                {
                  "type": "tool_use",
                  "name": "list_directory",
                  "input": {"path": "."}
                }
              ]
            }
            ```
      ---
      body(LlmResponseFromA): {
        content: | type | text |
                 | text | Claude已看到截图。 |
      }
      """
    当用户发送带图片附件的消息"anthropic 看图"，图片文字为"ANTHROPIC OCR CHECK"
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       Claude已看到截图。

                       ---
                       ⏱️ 耗时 0秒
                       ```
        } ... ]
      }
      """
    并且数据应为:
      """
      MockApi::filter: { POST: '/v1/messages' } : [ ... {
        body.json: {
          messages[0].content: [{
            type: text
            text::should.endsWith: 'Now answer my question: anthropic 看图'
          }, {
            type: image
            source: {
              type: base64
              media_type: image/png
              data.ocr: 'ANTHROPIC OCR CHECK'
            }
          }]
        }
      }]
      """
