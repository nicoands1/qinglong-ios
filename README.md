# 青龙客户端 4.1.1（411）社区修订版

2027-01-01 修改。基于 LinxiDev/qinglong-app 的 develop 提交 32761298b5dfecb868500ca91944bcde3ea88fa0，沿用 AGPL-3.0。此版为独立修改，版本号由本次修订指定。上游说明和原始署名保留在 README-upstream.md，许可证见 LICENSE。

## 本次修改

- 登录页可粘贴包含子路径的登录网址，处理首尾空格、页面参数、片段、国际化域名及 IPv6。检查端口，不接受地址内嵌账号。登录失败不自动切换已保存的账号地址，缺少有效凭证时不进入主页。仅 404、405 回退旧版登录接口，不对密码错误重复提交。两步验证不附带上一账号的登录信息。未保存密码时保持取消勾选。
- 恢复系统 HTTPS 证书校验，禁止面板请求自动重定向，关闭网络调试中对请求和响应正文的输出。请填写最终的面板根地址，优先用 HTTPS。旧版使用的未受信任自签证书会被拒绝。此版本保留原有的账号本地存储机制，没有迁移到钥匙串。共用设备请勿勾选记住密码。
- 兼容带 v 的版本号。任务列表按请求次序隔离刷新、搜索和分页结果，按任务 ID 去重，分页失败保留当前列表，支持手动重试。修复列表滚动和批量选择范围，旧版禁用任务不再混入空闲列表。全选限已加载的可见任务。桌面快捷操作明确显示范围并要求确认。
- 日志中心、任务历史和订阅历史使用 64 KiB 分页，提供开头、上一页、下一页、末尾、刷新和失败重试，使用服务端字节偏移量。分享按钮只分享当前页。旧版日志接口仍读取全文，文件名和路径分别编码。接入订阅历史的 filename 和 directory 字段。实时日志空响应及失败时可点按刷新。
- iOS 使用 Flutter 构建版本号，补充局域网用途说明，清除原项目的开发团队设置。默认使用空的签名权限文件，未启用原团队的 iCloud 容器。需要云同步时请在自己的 Apple 开发者团队下另外配置容器和应用内对应标识。最低 iOS 15.0。
- 依赖锁文件使用 pub.dev，基于 Flutter 3.50.4。包内只保留手动运行的 iOS 构建工作流，不自动发版。

## 构建方式

Windows 用户可将工程根目录全部内容（含 .github）放到自己的 GitHub 私有仓库默认分支，手动运行 Actions 中的 Build Qinglong iOS 4.1.1。也可使用随附网页说明中的压缩包上传方式。运行结束后从 Artifacts 下载 Qinglong-4.1.1-unsigned。macOS 运行器会消耗 GitHub Actions 用量，请先查看账号额度。

在已配置 Flutter 3.50.4、Xcode 和 CocoaPods 的 Mac 上，从项目根目录执行以下命令。

```bash
flutter pub get --enforce-lockfile
dart analyze lib test
flutter test --no-pub
bash tool/build_ios.sh
```

构建输出为 build/export/Qinglong-4.1.1-unsigned.ipa 和校验文件。脚本会核验安装包内版本号为 4.1.1、构建号为 411。未签名 IPA 不能直接点开安装。如需通过 Xcode 装机，打开 ios/Runner.xcworkspace，选择 Runner 的 Signing & Capabilities，设置自己的 Team 和可用的 Bundle Identifier，连接自己的 iPhone 后运行。使用不同的标识会创建独立应用，不会自动迁移旧账号。请先保留旧版并确认面板登录和两步验证可用。

## 验证范围

在 Windows 使用 Flutter 3.50.4 / Dart 3.14.4 运行 52 项测试通过，其中新增 13 项。包含本机回环 HTTP 模拟服务和组件测试。dart analyze lib test 无问题。没有连接真实面板、运行线上任务、签名、完成 Xcode 编译或 iPhone 真机测试。首次使用建议先确认只读的任务列表和日志，再用自己的无副作用测试任务检查运行和停止。

## 上游与接口依据

- https://github.com/lffw001/qinglong_app/tree/f88f968e414090df55f2e7db3bd5c8baa092b0b7
- https://github.com/LinxiDev/qinglong-app/tree/32761298b5dfecb868500ca91944bcde3ea88fa0
- https://github.com/LinxiDev/qinglong-app/releases/tag/v4.1.0
- https://github.com/whyour/qinglong/blob/v2.25.0/back/api/log.ts
- https://github.com/whyour/qinglong/blob/v2.25.0/back/shared/logReader.ts
- https://github.com/whyour/qinglong/blob/v2.25.0/back/services/subscription.ts
- https://github.com/whyour/qinglong/blob/v2.25.0/back/api/user.ts

向他人分发修改版或提供网络服务时请遵循随附 AGPL-3.0 许可并提供相应源码。应用内原有版本检查指向上游发布页，不会自动提供此独立修订版。
