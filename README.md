# 栖律 QILV

栖律是一款本地优先的跨平台音乐应用。Go 核心负责曲库、音源与音乐工具；Flutter 提供桌面和移动端界面。音乐工具箱和 AI 助手是产品的一部分，不是外挂。

## 当前状态

MVP 已打通 Windows 桌面端的本地曲库索引、搜索与播放、收藏和歌单、跨源搜索、重复曲目候选检查，以及兼容 OpenAI API 的 AI 助手。Android/iOS 的 Go 核心启动和系统目录授权适配仍在开发中，当前不能视为完整移动端版本。

## 技术栈

- Go：本地音乐核心、SQLite、音乐源适配、任务和 API
- Flutter：Windows、Android、iOS、macOS、Linux 与 Web 客户端
- [`music-lib`](https://github.com/guohuiyuan/music-lib)：在线音乐源能力

## 本地开发

需要 Go 1.26+、Flutter stable 和 Dart。当前桌面 MVP 首先验证 Windows。

```powershell
# 终端 1：启动 Go 核心
cd backend
go run ./cmd/qilv-core

# 终端 2：启动 Flutter 桌面客户端
cd app
flutter pub get
flutter run -d windows
```

核心默认只监听 `127.0.0.1:43821`，数据保存在系统用户配置目录下的 `QILV/qilv.db`。可通过 `QILV_DATA_DIR` 修改数据目录、通过 `QILV_PORT` 修改端口；客户端和核心的 `QILV_API_TOKEN` 必须一致。开发默认令牌为 `qilv-local-dev`，正式分发前必须换成每台设备随机生成并安全保存的令牌。

桌面版通过系统目录选择器扫描音乐。Android 的 Storage Access Framework 返回 `content://` 授权，尚未接入 Go 扫描器；移动端核心进程的生命周期集成也未完成。在线搜索仅显示各音源返回的元数据；在线曲目播放/下载能力需要按各提供方实际能力与授权单独接入。AI 助手需要用户自行配置 OpenAI 兼容 API，密钥保存在设备安全存储中。

## 许可证

本项目采用 AGPL-3.0-only，详见 [`LICENSE`](LICENSE)。

English README: [`README.en.md`](README.en.md)
