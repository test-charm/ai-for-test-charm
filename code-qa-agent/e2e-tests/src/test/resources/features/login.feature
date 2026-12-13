# language: zh-CN
功能: 登录

  场景: 用户名为空登录失败
    当POST form "/login":
      """
      {
        username: ' '
        password: test-password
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

  场景: 密码错误登录失败
    当POST form "/login":
      """
      {
        username: joseph
        password: wrong-password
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

  场景: 密码超过72字节登录失败
    当POST form "/login":
      """
      {
        username: joseph
        password: aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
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

  场景: 用户名不存在登录失败
    当POST form "/login":
      """
      {
        username: nobody
        password: test-password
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

  场景: 有效用户名密码登录成功
    当POST form "/login":
      """
      {
        username: joseph
        password: test-password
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
