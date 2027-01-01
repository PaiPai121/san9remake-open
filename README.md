# 三国九 · 重铸

基于 Godot 4.7.2 的回合策略游戏开发项目。这里公开游戏逻辑、界面、原生扩展和开发工具。

## 想玩游戏？

前往 [v0.1.0-beta.1 公开测试版](https://github.com/PaiPai121/san9remake-open/releases/tag/v0.1.0-beta.1)，在页面下方的 **Assets** 中选择与你设备对应的安装包。可用平台、安装步骤和测试限制见发布页。

安装包已内置游戏数据，可以离线运行。GitHub 自动生成的 Source code 压缩包只含源码，无法直接游玩。建议测试时使用多个存档，避免覆盖重要进度。

## 阅读和检查源码

无需游戏资源即可用 Godot 4.7.2 导入项目并检查脚本。在仓库根目录执行以下命令，确保 Godot 可执行文件名为 godot 或替换成实际路径。

```sh
godot --headless --path game --import
godot --headless --path game --check-only --script res://presentation/screens/startup_screen.gd
```

- [游戏系统](game/core) 包含战役状态、命令、战斗和存档等逻辑。
- [表现层](game/presentation) 负责地图、菜单和界面交互。
- [战役配置](game/data/campaigns) 定义场景范围及数据引用。
- [原生扩展](native) 处理像素、音量和影片解码。扩展描述保存在 extensions，启动器会在编译完成后安装它们。

## 在 Apple Silicon Mac 上运行源码

**需要匹配的已转换数据目录**，其中包含 assets/original 和 imported。目前没有随仓库发布该目录，也不支持直接导入原版 ZIP。没有这份数据时请先使用上面的源码检查流程。

准备 Python 3.12、Xcode 命令行工具、Godot 4.7.2 以及可在终端运行的 FFmpeg 8.0.1。先把下方路径换成你的数据目录。导入会校验数据并复制到 game，已有目录不会被覆盖。仅检查时可将 --import-only 换成 --check。

```sh
python3 play.py --data "/path/to/converted/game" --import-only
mkdir -p engine/movie-ffmpeg
curl -fL https://ffmpeg.org/releases/ffmpeg-8.0.1.tar.xz -o engine/movie-ffmpeg/ffmpeg-8.0.1.tar.xz
python3 tools/build_pixel_extension.py
python3 tools/build_directsound_gain.py
python3 tools/build_movie_video.py
python3 play.py --godot /Applications/Godot.app/Contents/MacOS/Godot
```

视频构建脚本会检查上游源码的 SHA-256、应用仓库中的补丁并对照本地影片逐帧检查。再次启动只需最后一条命令。出现数据版本不匹配时，按提示检查对应目录，保留原文件并在新目录中重新导入。

## 反馈与许可

请在 [Issues](https://github.com/PaiPai121/san9remake-open/issues) 附上平台、版本、剧本、势力、复现步骤和预期结果。请勿上传游戏资源、签名文件或带个人信息的日志。

自研代码使用 [MIT](LICENSE)。游戏内容及第三方组件的授权范围见 [NOTICE](NOTICE.md)。
