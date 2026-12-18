# Field Recorder

Flutter 3.50.3 · iOS 15+ · 1.1.0+2 · Android scaffold

面向已部署兼容服务的纯原生顾问客户端（不依赖手机网页，无需配对码）。支持构建时通过 `--dart-define=DEFAULT_SERVER_URL=https://...` 注入企业服务地址（公开源码仓库不写死私有地址）；顾问首次登录账号后，客户端在应用私有沙盒保持登录态，日常打开直接进入原生四栏工作台（录音 / 会谈 / 报告 / 我的）。

支持选择或新建客户、确认授权后现场录音或从系统文件导入音频、查看转写与知识依据及内部判断、核对对客正文并生成客户与顾问两份 PDF，分别通过系统原生分享面板转发或保存；顾问简报仅供内部。模型与知识库由服务器统一管理，手机不保存模型密钥。

待上传音频保存在应用私有目录，重新打开后可恢复未上传草稿。录音期间保持前台，不保证强制退出后的录音完整。退出登录使该顾问所有端的旧登录同时失效。`share_plus` 使用 BSD-3-Clause 许可。

运行 `flutter pub get --enforce-lockfile`、`flutter analyze`、`flutter test`。在 macOS 上使用 `flutter build ios --release --no-codesign`（可选附加 `--dart-define=DEFAULT_SERVER_URL=...`）。工作流产出未签名设备包，安装需要有效签名。本仓库不提供服务器、账号或测试数据。
