# 栖律 QILV

栖律是一款本地优先的跨平台音乐应用。Go 核心负责曲库、音源与音乐工具；Flutter 提供桌面和移动端界面。音乐工具箱和 AI 助手是产品的一部分，不是外挂。

## 当前状态

`v3.1.0` 已整合 Windows 桌面端与 Android 客户端：本地曲库索引、排序、搜索与播放、播放队列/随机/循环、交叉淡化、统一音量、后台媒体会话与锁屏控制、收藏和歌单、音乐工具箱（库内元数据、实际音频标签写入、文件重命名与目录整理、缺失封面与歌词补全、歌词、JSON 备份、M3U 导入导出（同名歌单支持合并/新建副本/覆盖）、重复候选、缓存与在线下载管理）、可选启用的兼容 OpenAI API 流式 AI 助手（含只读工具与需确认的写工具）、以及按音源能力与授权门控的在线搜索/播放/歌词/下载。Windows 便携版内置 `qilv-core.exe` 并自动以每台设备独立令牌启动；Android 在模拟器与实体设备上验证了 Go 核心启动、SAF 曲库扫描、缓存播放、元数据编辑、后台播放、公共音乐目录下载与在线交互，并已在本地构建出 `arm64-v8a`/`armeabi-v7a` 单 ABI APK；iOS 仅完成源码与构建脚本，尚未在 macOS/Xcode 编译验证。平台支持详情见 [`docs/platform-support.md`](docs/platform-support.md)。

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

开发模式下核心默认只监听 `127.0.0.1:43821`，数据保存在系统用户配置目录下的 `QILV/qilv.db`。可通过 `QILV_DATA_DIR` 修改数据目录、通过 `QILV_PORT` 修改端口；客户端和核心的 `QILV_API_TOKEN` 必须一致。Windows 便携发布包内置 `qilv-core.exe`，启动 `qilv.exe` 时会自动生成并安全保存每台设备的随机令牌、启动核心并在退出时关闭核心；`QILV_API_TOKEN` 或 `QILV_DATA_DIR` 仍可显式覆盖开发配置。

桌面版启动时会自动扫描 `~/Music`（或 `XDG_MUSIC_DIR`），Android 在授予音频权限后会自动扫描设备 `Music` 目录；仍可通过系统目录选择器或 Storage Access Framework（SAF）手动添加其他音乐目录。从后台回到应用时可按设置自动刷新已添加目录，桌面重新扫描会移除磁盘上已不存在的曲目，手动校准过的曲库元数据会保留；在「设置 → 曲库与扫描」中可查看已添加目录并确认移除目录，移除只会清除目录记录和对应曲库索引，不会删除文件或 Android 文档。曲目以本地路径或 `content://` URI 入库，Android 开始播放时暂存到应用私有缓存（上限 512 MB）供播放器读取；扫描与播放不会修改原文件。用户可在曲目菜单或批量操作中选择「写入音频标签」，确认后将曲库中的歌名、歌手、专辑与已有封面写入本地 MP3/FLAC/M4A 文件标签；Android `content://` 曲目会先复制到临时文件写入标签，再通过系统 ContentResolver 写回原文件（需要该曲目或 SAF 文件夹的写入权限，授权文件夹时会同时申请持久读写权限）；Android SAF 文件夹中的曲目还能读取和写入同目录 `.lrc` 歌词文件（不覆盖已有歌词）；批量操作中也可选择「编辑信息」只更新所选曲目的曲库显示歌名、歌手或专辑（不改动音频文件、标签或封面，支持 `content://` 曲目）；也可以在批量操作或曲目菜单中选择「整理文件」，按模板重命名本地文件或整理到歌手/专辑子目录，并同步更新曲库、歌单、收藏、播放历史、听歌统计、缓存封面与同名 `.lrc` 歌词，不会覆盖已有文件；Android SAF 文件夹中的曲目同样可以通过系统文档接口重命名、移动或在所选文件夹内创建子目录（需要文件夹写入权限，MediaStore 曲目仍会跳过）；整理完成后可在结果弹窗中撤销本次整理，也可在工具箱中点击「撤销文件整理」恢复最近一次整理，原位置被占用时会跳过冲突项且支持稍后重试。Android 构建使用 NDK/cgo 版 SQLite 驱动，桌面端继续使用纯 Go 驱动，以避开 Android x86_64 的 seccomp 对旧 `stat/lstat` 系统调用的拦截。在线功能默认关闭：需要先在“发现”页同意在线使用说明后开启；各音源的真实能力、Cookie 要求、地区与授权说明见 [`docs/provider-capabilities.md`](docs/provider-capabilities.md)，并可通过 `GET /api/v1/sources` 查询。在线播放仅解析你有权访问的音频流，下载保存到公共音乐目录（桌面 `~/Music/qilv/`，Android `Music/qilv/`）并做 SHA-256 去重，可选择转换格式并写入歌曲标签与封面；不绕过 DRM。音源 Cookie 只保存在设备安全存储中，不写入数据库。AI 助手为可选标签页，需在设置中启用并配置 API Key，密钥保存在设备安全存储中。

Android 构建按单一 ABI 进行：脚本会用同一个架构分别构建 Flutter APK 和 Go Mobile 核心，不会打入多架构库。Windows 上的 Android Studio 模拟器通常使用 `x86_64`：

```powershell
.\scripts\build-android.ps1 -Architecture x86_64 -Mode debug
```

可选架构为 `x86_64`、`arm64-v8a`、`armeabi-v7a`，模式为 `debug`、`profile`、`release`。构建需要安装 Go、Android SDK 和 NDK，并由开发者自行接受对应的 Android SDK licenses。核心启动、SAF 授权/扫描、重启后持久授权与缓存播放已在本机 Android 16 x86_64 模拟器验证，仍需在实体设备上验证。

## 文档与发布

- 常见问题：[`docs/faq.md`](docs/faq.md)
- 平台支持矩阵：[`docs/platform-support.md`](docs/platform-support.md)
- 已知问题与限制：[`docs/known-issues.md`](docs/known-issues.md)
- 在线音源能力/授权矩阵：[`docs/provider-capabilities.md`](docs/provider-capabilities.md)
- `music-lib` 能力盘点与接入机会：[`docs/music-lib-capabilities.md`](docs/music-lib-capabilities.md)
- `v2.x.x → v3.0.0` 开发计划：[`docs/roadmap-v3.md`](docs/roadmap-v3.md)
- 发布资产命名规范：[`docs/asset-naming.md`](docs/asset-naming.md)
- 安全、隐私与许可证审查：[`docs/security-privacy.md`](docs/security-privacy.md)
- AI 助手工具、权限与数据流：[docs/assistant.md](docs/assistant.md)
- 发布流程与签名输入：[`docs/release-process.md`](docs/release-process.md)
- 性能预算：[`docs/performance-budgets.md`](docs/performance-budgets.md)

版本更新使用 `.\scripts\bump-version.ps1 -Version <版本>`；发布产物由 `.\scripts\release.ps1` 构建到 `dist/v<版本>/` 并生成 `SHA256SUMS.txt`。Android release 构建必须通过环境变量提供签名密钥库信息，缺少时脚本会直接失败；iOS 需在 macOS 上运行 `scripts/release-ios.sh`。

## 许可证

本项目采用 AGPL-3.0-only，详见 [`LICENSE`](LICENSE)。

English README: [`README.en.md`](README.en.md)
