# 青龙助手（qlclient）— 青龙面板 iOS 客户端重建版

原「青龙客户端 3.0.0」的 Dart 代码是 AOT 快照、仓库已关，无法在其上加页面加功能。
本工程按原包的接口表（`/api/user/login`、`/api/envs`、`/api/crons`、`/api/scripts`、`/api/subscriptions`、`/api/configs`、`/api/dependencies`、`/api/apps`、`/api/logs`、`/api/system`、`/api/user/notification`、`/api/user/two-factor/login`）重写了一个 Flutter 客户端，并去掉全部本地 VIP 限制。

## 相对原包的改动

| 项 | 原包 3.0.0 | 本工程 |
|---|---|---|
| 多账号同时登录 | 免费限 3 个，SVIP 不限 | 不限，账号列表在顶栏点标题切换 |
| 账号历史记录 | 免费限 5 条，SVIP 不限 | 不限 |
| 备份 / 还原 | 仅 SVIP + iCloud | 更多页「备份与恢复」JSON 导出/导入，无 iCloud 依赖 |
| 环境变量 | 单条增删改、排序 | 全选 / 批量启用/禁用/删除、导出到剪贴板、JSON 导入、长按复制值 |
| 定时任务 | 单条操作，cron 靠外链 | 长按多选批量运行/停止/启禁用/删除；新增/编辑内置 6 位 cron 生成器与 6 个预设 |
| 脚本 | CodeMirror 走外链 | 面板 scripts 树 + 等宽编辑器，查看/编辑/保存/复制 |
| 订阅 / 配置 / 依赖 / 日志 / OpenAPI | 有 | 有，独立页面，支持新增、编辑、运行、启禁用、删除、强制更新 |
| 主题 | 白/黑 | 跟随系统 / 浅色 / 深色，Material 3 |
| 二次验证 | 有入口 | 先用「Token 登录」走通 |

## 目录结构

```
qlclient/
├── pubspec.yaml
├── .github/workflows/ios.yml     # macOS runner 自动出未签名 IPA
└── lib/
    ├── main.dart                 # QlApp + HomeShell（底部 5 tab、账号切换 sheet）
    ├── core/
    │   ├── ql_api.dart           # 全部接口封装 + 统一错误处理
    │   ├── store.dart            # 多账号持久化（SharedPreferences：ql_accounts/ql_current/ql_theme）
    │   └── ui.dart               # toast / confirm / prompt / FutureView / 时间格式
    └── pages/
        ├── login_page.dart       # 地址 + 用户名密码 或 粘贴 Token
        ├── dashboard_page.dart   # 面板信息 + 任务/变量/订阅/脚本 统计
        ├── cron_page.dart        # 任务列表 + 多选批量 + CronEditPage（cron 生成器）
        ├── env_page.dart         # 变量列表 + 批量 + 导入导出
        ├── script_page.dart      # scripts 树 + ScriptEditPage
        ├── sub_page.dart         # 订阅管理
        ├── config_page.dart      # 配置文件
        ├── dep_page.dart         # 依赖管理
        ├── log_page.dart         # 日志树 + LogDetailPage
        ├── app_page.dart         # OpenAPI 应用（appkey + scopes）
        └── more_page.dart        # 更多 + BackupPage（JSON 备份/恢复）
```

## 用 GitHub Actions 出 IPA

1. 在 GitHub 新建空仓库（私有/公开都行），把 `qlclient/` 目录里的全部内容推到 `main` 分支（`.github` 目录不要漏）。
2. 仓库 → Actions → 左侧 `Build iOS (unsigned IPA)` → `Run workflow`；push 到 main 也会自动触发。
3. 流程：`macos-14` → 安装 Flutter 3.22.3 → 备份 `lib/` 与 `pubspec.yaml` → `flutter create --platforms=ios .` 生成 Runner 工程 → 还原源码 → 用 python3 plistlib 写入显示名「青龙助手」、`NSAppTransportSecurity.NSAllowsArbitraryLoads=true`（HTTP 面板必需）、`NSLocalNetworkUsageDescription` → `flutter pub get` → `flutter analyze`（不阻塞）→ `flutter build ios --release --no-codesign` → 打包 `Payload/Runner.app` 为 `qlclient-unsigned.ipa` → 上传 artifact。
4. 构建结束在 artifact 里下载 `qlclient-unsigned-ipa`（30 天有效）。

## 安装（未签名包必须自签）

- Windows：Sideloadly 选该 IPA + 自己的 Apple ID；或爱思助手 → 我的应用 → 导入 IPA → IPA 签名。
- macOS：Xcode 新建空白工程不用，直接用 Sideloadly / AltStore。
- 免费 Apple ID 签名 7 天有效，到期重签；有 TrollStore（iOS 14.0–16.6.1 部分版本）可免签持久安装。
- 同 Bundle ID 覆盖安装前建议先删旧包；本包 Bundle ID 为 `com.qlclient.qlclient`。

## 本地构建（有 Mac 时）

```bash
cd qlclient
flutter create --platforms=ios --org com.qlclient --project-name qlclient .
# 恢复被 create 覆盖的文件（如 main.dart 被重写）
flutter pub get
flutter build ios --release --no-codesign      # 出 build/ios/iphoneos/Runner.app
# 或带签名直接出 ipa：
flutter build ipa --release
```

## 接口对接说明（版本差异）

- 登录：`POST /api/user/login {username, password}`，取 `data.token`，后续请求头 `Authorization: Bearer <token>`。
- 列表：`GET /api/envs|crons|subscriptions|configs|dependencies|apps?searchValue=&page=&size=`，兼容 `data.data` 与 `data` 两种返回。
- 批量操作统一传 `{"ids": [...]}`。
- 环境变量启用优先 `PUT /api/envs/enable2`，失败自动回退 `PUT /api/envs/enable`（兼容老面板）。
- 脚本：列表 `GET /api/scripts`；读 `GET /api/scripts/files?file=<path>`；存 `PUT /api/scripts/files {filename, content}`。
- 日志：`GET /api/logs` 取树，文件内容 `GET /api/logs/<path>`。
- 面板版本差异功能（如订阅管理需青龙 2.9+）由面板自身返回 message，界面 toast 原样展示。
- 若某个面板版本字段名不同（如 `isDisabled` 用 `status` 表示），页面已做兼容判断。

## 注意

- 导出的备份 JSON 含各面板 token，等同登录态，别外传。
- 全部请求直连你填写的面板地址，无任何中转服务器；面板用 http 时依赖打包时写入的 ATS 例外。

## 参考项目与已落地的修正（2026-12-23）

对照 `whyour/qinglong`（v2.25.0）、`Xx1aoy1/qinglong-ios`（SwiftUI，146 条路由）、`luckxine/qinglong-app`（Flutter）三份实现，已回填到本工程：

| 来源 | 学到的点 | 落地位置 |
|---|---|---|
| Xx1aoy1/qinglong-ios APIClient | 面板按 User-Agent 分平台槽位（`ios\|iphone\|ipad\|ipod` 归 mobile，每槽位 10 个 token），UA 必须带 iOS | `core/ql_api.dart` `userAgent` 默认 `QinglongAssistant/1.0.0 (iPhone; iOS 17.0) Mobile/15E148` |
| 同上 Env/Cron/Subscription Service | 批量接口 body 是**裸 ids 数组**，不是 `{ids:[...]}`；新建 env/依赖是**数组体** | `ql_api.dart` `_idsOf()` / `_intOf()`，`createEnv`、`createDep` |
| 同上 ScriptService | 脚本树 `GET /api/scripts?path=`、读 `GET /api/scripts/detail?path=&file=`、存 `PUT /api/scripts {filename,path,content}`、新建 `POST`、运行 `PUT /api/scripts/run` | `scripts()/scriptContent()/saveScript()/runScript()` |
| 同上 ConfigService | 配置是文件式 API：`GET /api/configs/files`、`GET /api/configs/detail?path=`、`POST /api/configs/save {name,content}` | `configFiles()/configContent()/configSave()`，`pages/config_page.dart` 重写 |
| 同上 LogService | `GET /api/logs` 返回嵌套树（key/parent），详情走 `GET /api/logs/detail?path=&file=&offset=&limit=&tail=` 分片 | `logDetail()` + `LogChunk`，`pages/log_page.dart` 支持 offset 增量与 3s 自动跟随 |
| 同上 DependenceService | 重装是 `PUT /api/dependencies/reinstall`（裸 ids），`DELETE /api/dependencies/force` 是强制删除 | `reinstallDeps()`，`pages/dep_page.dart` |
| 同上 CronService | 2.22+ `/api/crons` 返回 `{data,total}`，更早是裸数组；单任务日志 `/api/crons/:id/log`、历史 `/api/crons/:id/logs`、实例 `/api/crons/:id/instances` | `paged()` 双形态兼容、`cronLog()` |
| luckxine/qinglong-app FAQ | 中文域名必须转 punycode（`xn--`），否则登录失败 | `core/punycode.dart` + `normalizeUrl()` |
| 同上 | 按面板版本隐藏/提示不兼容功能 | `QlApi.versionAtLeast()`，首页对 < 2.22 给出提示 |
| whyour/qinglong README | 提供 `@whyour/qinglong-cli` 与 OpenAPI 文档，可用于核对路由与后续接 client_id/secret 登录 | 待办（见下） |

### 第二轮已落地（2026-12-23）

| 项 | 内容 | 位置 |
|---|---|---|
| 两步验证 TOTP | 登录返回 code 420 自动弹验证码框，走 `PUT /api/user/two-factor/login {username,password,code}`；安全页可 `GET /api/user/two-factor/init` 取密钥、`PUT .../active` 激活、`PUT .../deactivate` 解绑 | `pages/login_page.dart`、`pages/security_page.dart`、`ql_api.dart` |
| 账号安全 | 改用户名/密码 `PUT /api/user {username,password}`（改完自动退出让重新登录）、登录日志 `GET /api/user/login-log` | `pages/security_page.dart` |
| 通知设置 | `GET/PUT /api/user/notification`：不写死字段表，整包 key-value 泛化编辑（bool/int/数组自动还原类型），带 key 筛选，点保存即让面板发测试通知 | `pages/notification_page.dart` |
| cron 高级字段 | `task_before` / `task_after` / `log_name` / `work_dir` / `extra_schedules`（多行转 `[{schedule}]`）/ `allow_multiple_instances` / `skip_if_pending`，更新时保留原 `labels`/`sub_id`；schedule 支持 `@once`、`@boot` | `pages/cron_page.dart` |
| 单任务日志页 | 实时日志 `GET /api/crons/:id/log?offset=&limit=&tail=` 3s 增量跟随；历史日志 `GET /api/crons/:id/logs` → 点开走 `/api/logs/detail`；运行实例 `GET /api/crons/:id/instances` + `POST .../instances/:iid/stop` 停止 | `pages/cron_log_page.dart` |
| 脚本本地历史 | 保存前把旧内容压入 SharedPreferences（每文件保留 10 版），编辑页「历史」按钮可恢复，不依赖服务器 | `pages/script_page.dart` |

### 第三轮已落地（2026-12-23）

| 项 | 内容 | 位置 |
|---|---|---|
| 订阅类型与调度 | 新建/编辑对齐 v2.25 必填字段：`type`（ql/gitee/github 可手填）、`alias`、`schedule_type`（crontab ｜ interval）、`schedule` 与 `interval_schedule {type,value}`；其它字段（pull_type/pull_option/branch/extensions/sub_before/sub_after/proxy/autoAddCron/autoDelCron…）原样保留不清空 | `pages/sub_page.dart` |
| 订阅拉取日志 | 订阅菜单新增「拉取日志」：`GET /api/subscriptions/:id/log` 3s 增量跟随 + `/:id/logs` 历史文件列表，点开走 `/api/logs/detail` | `pages/sub_page.dart`（`SubLogPage`）、`ql_api.dart` `subLog/subLogFiles` |
| OpenAPI 登录/管理 | 登录页新增「ClientID/Secret」：`GET /api/auth/token?client_id=&client_secret=`；应用页支持编辑 `PUT /api/apps {id,name,scopes}`、重置密钥 `PUT /api/apps/:id/reset-secret`、长按复制密钥/client_id | `pages/login_page.dart`、`pages/app_page.dart`、`ql_api.dart` `authToken/updateApp/resetAppSecret` |
| 系统运维页 | ① 面板设置 `GET /api/system/config` + 按项 `PUT /api/system/config/<key>`（标题/时区/语言/日志保留天数/并发/依赖代理/三类镜像/全局 SSH 私钥）；② 命令调试 `PUT /api/system/command-run` + `command-stop`；③ 系统日志 `GET/DELETE /api/system/log`；④ 更新检查 `PUT /api/system/update-check`；⑤ 清理依赖缓存 `PUT /api/system/config/dependence-clean`；⑥ 重载 `PUT /api/system/reload` | `pages/system_page.dart`（新）、`ql_api.dart` |
| 脚本完整管理 | 新建文件/新建目录（`POST /api/scripts`）、长按节点：运行（`PUT /api/scripts/run`）/重命名（`PUT /api/scripts/rename`）/删除（`DELETE /api/scripts`，type file ｜ directory）/在目录内新建文件；编辑页顶栏加「运行」与行数统计 | `pages/script_page.dart`、`ql_api.dart` |
| 重接口缓存 | `core/cache.dart` 内存缓存 + 依赖页 stale-while-revalidate：先显上次列表再后台刷新，刷新失败顶部黄条提示仍展示缓存 | `core/cache.dart`、`pages/dep_page.dart` |

### 第四轮已落地（2026-12-23）

| 项 | 内容 | 位置 |
|---|---|---|
| 内置语法高亮 | 自写 `CodeHighlightingController`：正则给 字符串/注释/关键字/数字 上色，零第三方依赖；文本 >60KB 或输入法组字中自动退回原生渲染；脚本编辑页与配置编辑页均可开关 | `core/highlight.dart`、`script_page.dart`、`config_page.dart` |
| 命令调试真流式 | `http.Client().send()` 读 chunked 响应，逐块追加输出；停止 = 取消订阅 + `PUT /api/system/command-stop` | `ql_api.dart` `commandRunStream`、`system_page.dart` |
| 脚本上传 / 下载 | 上传：`file_picker` 选文件 → multipart `POST /api/scripts`（filename/path/file）；下载：`POST /api/scripts/download` 原始字节 → 写入 App 文档目录并提示路径 | `ql_api.dart` `scriptUpload/scriptDownload`、`script_page.dart` |
| 面板数据 tgz 导出 / 导入 | 导出：`PUT /api/system/data/export {type:[...]}` → 写 `ql-backup-<ts>.tgz` 到文档目录；导入：`file_picker` 选 tgz → multipart `PUT /api/system/data/import`（字段 data） | `ql_api.dart` `exportData/importData`、`system_page.dart` |
| 沙盒可见性 | CI 的 Info.plist 步骤追加 `UIFileSharingEnabled`、`LSSupportsOpeningDocumentsInPlace`，导出物在「文件」App 的青龙助手下可见 | `.github/workflows/ios.yml` |
| 新增依赖 | `path_provider ^2.1.3`、`file_picker ^8.0.6`（其余不变） | `pubspec.yaml` |

### 检查记录（本机无 Flutter，用脚本做静态核对）

- 括号/引号词法配对：22 个 dart 文件全通过
- 本地 import 路径存在性：全通过
- `store.api.<method>(` 调用与 `core/ql_api.dart` 定义交叉比对：69 个方法全部命中，无悬空引用
- 修掉的问题：`importData` 里 `http.MediaType` 依赖 http_parser 隐式导入 → 去掉 contentType 参数；系统页导出类型输入框每次 build 新建 controller → 改为 state 字段并 dispose；`flutter create` 生成 test 目录会引入 analyze 噪音 → CI 里 `rm -rf test`

### 剩余待办（可选）

1. 系统运维里命令输出按 ANSI 颜色渲染（面板输出带转义色码时可解析）
2. 应用内文件浏览（浏览 App 文档目录里下载的脚本 / 备份，支持删除）
3. 定时任务列表支持置顶/标签筛选（`PUT /api/crons/pin|unpin`、`POST /api/crons/labels`）
