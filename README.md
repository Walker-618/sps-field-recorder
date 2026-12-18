# Field Recorder

Flutter 3.50.3 · iOS 15+ · 1.2.0+4 · Android scaffold

面向已部署兼容服务的纯原生顾问客户端（不依赖手机网页，无需配对码）。支持构建时通过 `--dart-define=DEFAULT_SERVER_URL=https://...` 注入企业服务地址（公开源码仓库不写死私有地址）；首次登录后保持会话，iOS 令牌放 Keychain，日常打开进入今日 / 客户 / 方案 / 我的。

支持选择或新建客户、确认授权后现场录音或从系统文件导入音频、查看转写与知识依据及内部判断、核对对客正文并生成客户与顾问两份 PDF，分别通过系统原生分享面板转发或保存；顾问简报仅供内部。模型与知识库由服务器统一管理，手机不保存模型密钥。

开始会谈与记录跟进均先选择客户；跟进支持口述转写、编辑后提交、安排具体事项与日期。今日只读取服务端按企业日历日筛选的未完成事项，普通记录不自动创建待办。需要兼容的 followups/tasks/dictation 服务接口。

待上传录音与每位客户的文字草稿保存在应用私有目录，按服务和账号分开；升级保留旧版待传文件。iOS 启用后台音频模式，App 内保留顶部状态，支持暂停/继续及系统中断状态提示。后台、锁屏、来电与蓝牙需真机验证；强制关闭不保证录音完整。没有自制锁屏实时活动扩展。退出登录使该顾问所有端旧登录同时失效。`share_plus` 使用 BSD-3-Clause 许可。

运行 `flutter pub get --enforce-lockfile`、`flutter analyze`、`flutter test`。在 macOS 上使用 `flutter build ios --release --no-codesign`（可选附加 `--dart-define=DEFAULT_SERVER_URL=...`）。工作流产出未签名设备包，安装需要有效签名。本仓库不提供服务器、账号或测试数据。
