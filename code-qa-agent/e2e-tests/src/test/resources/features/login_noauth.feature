# language: zh-CN
@no-auth
功能: 登录（未配置账号，不做密码校验）

  场景: 任意密码均可登录
    当POST form "/login":
      """
      {
        username: intern
        password: whatever
      }
      """
    那么response should be:
      """
      : {
        code=200
        body.json= {
          success: true
        }
      }
      """

  场景: 用户名为空登录失败
    当POST form "/login":
      """
      {
        username: ' '
        password: whatever
      }
      """
    那么response should be:
      """
      : {
        code=401
        body.json= {
          detail: credentialssignin
        }
      }
      """
