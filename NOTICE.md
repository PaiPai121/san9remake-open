# 授权范围与第三方声明

[MIT 许可](LICENSE)适用于本项目自研代码。游戏名称、商标、美术、音乐、音效、动画、剧本及其他游戏数据不随源码按 MIT 授权。发行包所含游戏内容的使用以随包说明为准。

## FFmpeg

视频解码依赖 [FFmpeg 8.0.1](https://ffmpeg.org/releases/ffmpeg-8.0.1.tar.xz)。本仓库保留 [WMV3 补丁](native/wmv3-final-skip.patch)及 [LGPL 2.1 许可文本](game/native/FFmpeg-COPYING.LGPLv2.1.txt)。补丁沿用上游 LGPL 2.1 或更新版本。构建参数见 [macOS 编译脚本](tools/build_movie_video.py)。

## Godot Engine

[Godot](https://godotengine.org/license/) 的扩展接口头文件沿用下列许可。

Copyright (c) 2014-present Godot Engine contributors.
Copyright (c) 2007-2014 Juan Linietsky, Ariel Manzur.

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in
all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
THE SOFTWARE.
