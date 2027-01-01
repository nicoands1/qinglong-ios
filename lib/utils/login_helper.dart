import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:qinglong_app/base/http/http.dart';
import 'package:qinglong_app/base/single_account_page.dart';
import 'package:qinglong_app/module/login/login_bean.dart';
import 'package:qinglong_app/utils/extension.dart';

class LoginHelper {
  static int success = 0;
  static int failed = 1;
  static int twiceLogin = 2;

  final String host;
  final String userName;
  final String password;
  final String? alias;
  final bool rememberPassword;

  LoginHelper(
    this.host,
    this.userName,
    this.password,
    this.rememberPassword,
    this.alias,
  );

  Future<int> login(BuildContext context) async {
    SingleAccountPageState.ofHttp(context)?.clear();
    SingleAccountPageState.ofHttp(context)?.host = host;

    // 先取出 Api，避免 await 之后再使用 context
    final api = SingleAccountPageState.ofApi(context);
    HttpResponse<LoginBean> response;

    if (loginByUserName()) {
      response = await api.login(userName, password);
    } else {
      response = await api.loginByClientId(userName, password);
    }
    // 路由不存在时才回退，避免密码错误时重复尝试。
    if (loginByUserName() && (response.code == 404 || response.code == 405)) {
      if (!context.mounted) return failed;
      response = await api.loginOld(userName, password);
    }
    if (!context.mounted) return failed;
    if (response.code == 420) return twiceLogin;
    return _finish(context, response);
  }

  Future<int> loginTwice(BuildContext context, String code) async {
    final response = await SingleAccountPageState.ofApi(context)
        .loginTwo(userName, password, code);
    if (!context.mounted) return failed;
    return _finish(context, response);
  }

  int _finish(BuildContext context, HttpResponse<LoginBean> response) {
    if (!response.success) {
      (response.message ?? '登录失败，请检查面板地址和账号').toast();
      return failed;
    }
    if (response.bean?.token?.trim().isNotEmpty != true) {
      '面板没有返回登录凭证，请检查面板地址和反向代理设置'.toast();
      return failed;
    }
    loginSuccess(context, response, userName, password);
    return success;
  }

  void loginSuccess(
    BuildContext context,
    HttpResponse<LoginBean> response,
    String userName,
    String password,
  ) {
    SingleAccountPageState.ofUserInfo(context).updateToken(
      SingleAccountPageState.of(context)?.index ?? 0,
      host,
      response.bean?.token ?? "",
      false,
      alias,
      userName: userName,
    );
    // 始终保存用户名用于历史账号展示与区分；密码仅在记住密码时保存
    SingleAccountPageState.ofUserInfo(context).updateUserName(
      host,
      userName,
      rememberPassword ? password : "",
      !loginByUserName(),
      alias,
    );
  }

  bool loginByUserName() {
    return true;
  }
}
