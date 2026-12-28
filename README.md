# 栖律 QILV

栖律是一款本地优先的跨平台音乐应用。Go 核心负责曲库、音源与音乐工具；Flutter 提供桌面和移动端界面。音乐工具箱和 AI 助手是产品的一部分，不是外挂。

## 当前状态

当前版本已打通 Windows 桌面端的本地曲库索引、搜索与播放、收藏和歌单、音乐工具箱（元数据/歌词/备份/M3U 导出/重复候选）、兼容 OpenAI API 的流式 AI 助手，以及按音源能力与授权门控的在线播放/下载与下载管理。Android 已在 x86_64 模拟器上验证 Go 核心启动、SAF 曲库扫描、缓存播放、元数据编辑与后台播放；iOS 适配仍在开发中，当前不能视为完整移动端版本。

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

桌面版通过系统目录选择器扫描音乐；Android 通过 Storage Access Framework（SAF）授权和扫描音乐目录，曲目以 `content://` URI 入库，开始播放时暂存到应用私有缓存（上限 512 MB）供播放器读取，原文件不会被修改。Android 构建使用 NDK/cgo 版 SQLite 驱动，桌面端继续使用纯 Go 驱动，以避开 Android x86_64 的 seccomp 对旧 `stat/lstat` 系统调用的拦截。在线功能默认关闭：需要先在“发现”页同意在线使用说明后开启；各音源的真实能力、Cookie 要求、地区与授权说明见 [`docs/provider-capabilities.md`](docs/provider-capabilities.md)，并可通过 `GET /api/v1/sources` 查询。在线播放仅解析你有权访问的音频流，下载保存到应用数据目录并做 SHA-256 去重；不绕过 DRM、不改写音频标签、不内嵌封面。音源 Cookie 只保存在设备安全存储中，不写入数据库。AI 助手需要用户自行配置 OpenAI 兼容 API，密钥保存在设备安全存储中。

Android 构建按单一 ABI 进行：脚本会用同一个架构分别构建 Flutter APK 和 Go Mobile 核心，不会打入多架构库。Windows 上的 Android Studio 模拟器通常使用 `x86_64`：

```powershell
.\scripts\build-android.ps1 -Architecture x86_64 -Mode debug
```

可选架构为 `x86_64`、`arm64-v8a`、`armeabi-v7a`，模式为 `debug`、`profile`、`release`。构建需要安装 Go、Android SDK 和 NDK，并由开发者自行接受对应的 Android SDK licenses。核心启动、SAF 授权/扫描、重启后持久授权与缓存播放已在本机 Android 16 x86_64 模拟器验证，仍需在实体设备上验证。

## 许可证

本项目采用 AGPL-3.0-only，详见 [`LICENSE`](LICENSE)。

English README: [`README.en.md`](README.en.md)
