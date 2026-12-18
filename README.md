# Field Recorder

Flutter 3.50.3 · iOS 15+ · Android scaffold

面向已部署兼容服务的顾问采集客户端。使用工作台给出的 HTTPS 地址和一次性码配对，选择或创建客户，确认授权后录音或导入，最后手动归档。仅限合成数据。待上传音频保留在应用私有目录，退出配对后须重新配对。保持前台，不保证中断或强制退出后的录音完整。

运行 flutter pub get --enforce-lockfile、flutter analyze、flutter test。在 macOS 上使用 flutter build ios --release --no-codesign。工作流产出未签名设备包，安装需要有效签名。本仓库不提供服务器、账号或测试数据。
