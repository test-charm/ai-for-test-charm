# language: zh-CN
@custom-prompt
功能: 可配置的系统提示词

  @api-login
  场景: Chainlit 使用自定义系统提示词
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
            content: '自定义提示词回复。'
          }
        }]
      }
      """
    当用户发送消息"hello custom prompt"
    那么收到的 Socket.IO 事件应满足:
      """
      ::eventually: {
        receivedEvents::filter: {
          name= new_message
        } : [ ... {
          data.output= ```
                       自定义提示词回复。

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
          messages[0].content= 你是自定义部署的代码问答助手。
          messages[0].role= system
        }
      } {
        body.json: {
          messages[0].content= 你是自定义部署的代码问答助手。
          messages[0].role= system
        }
      }]
      """

  场景: Chainlit 启动时系统提示词文件不存在立即失败
    当以无效的系统提示词路径启动 "Chainlit"
    那么启动失败结果应满足:
      """
      : {
        exitCode: 1
        output::should.contains: 'FileNotFoundError'
        output::should.contains: '/app/nonexistent/system_prompt.md'
      }
      """

  场景: MCP 服务启动时系统提示词文件不存在立即失败
    当以无效的系统提示词路径启动 "MCP Server"
    那么启动失败结果应满足:
      """
      : {
        exitCode: 1
        output::should.contains: 'FileNotFoundError'
        output::should.contains: '/app/nonexistent/system_prompt.md'
      }
      """
