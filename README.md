# 浮译 · Float Translate

选中文字或框选屏幕，译文出现在鼠标旁边的毛玻璃小浮窗里，可以继续追问。设置窗口留在后台，不占任务栏和 Dock。

| 平台 | 源码目录 | 技术栈 | 默认快捷键 |
| --- | --- | --- | --- |
| Windows 10/11 | `Source/`（仓库根目录） | C# + WPF，.NET Framework 4.8 | `Ctrl + Alt + T` / `Ctrl + Alt + S` |
| macOS 12+ | `macos/` | Swift + AppKit，SPM 工程 | `⌥Q` / `⌥W` |

两个版本都没有第三方依赖，也不含任何遥测：原文、译文和截图只发送给你自己配置的 API 地址。

<p align="center">
  <img src="docs/images/preview-popup.png" alt="Windows 浮窗" width="46%">
  <img src="docs/images/macos-popup.png" alt="macOS 浮窗" width="46%">
</p>

## 功能

### 翻译

- **划词翻译**：在支持复制的程序里选中文字，按快捷键读取选区并翻译，翻译完成后还原剪贴板。
- **截图翻译**：框选屏幕文字，用你配置的视觉模型翻译；`Esc` 可取消框选。截图只在内存中使用，不写入历史。
- **多轮追问**：译文出来后就原句继续提问（语法、词义、语气、不同译法），多轮上下文一起发送；截图追问会重新附带原图。
- **翻译偏好**：可补充自己的要求，例如「保留技术术语，表达自然简洁」。
- **截图排版**：截图翻译按原图逐行对齐输出；发给模型的版式规则可以在设置里自定义。

### 浮窗

- **自适应大小**：按原文和译文长度调整宽高，长文本有更大的阅读区域，超出屏幕空间时滚动查看完整内容。
- **手动缩放**（Windows）：拖动边缘、四角或右下角；译文返回后保留手动尺寸，点「自适应」恢复自动调整。
- **常用操作**：复制译文、展开原文、置顶、重试、关闭；进行中的请求在关闭时取消。
- **毛玻璃外观**：Windows 使用系统 Acrylic，macOS 使用系统材质，都跟随桌面背景。

### 设置

- **自定义 API**：OpenAI 兼容的 Chat Completions 接口，可设置地址、密钥、文字模型、视觉模型。
- **追问思考强度**：跟随网关或指定 low / medium / high / max，只影响追问。
- **自定义快捷键**：直接按下组合键录入，保存时检测占用冲突。
- **本地历史**：最多 100 条，可关闭保存或清空；不保存截图。
- **后台常驻**：Windows 托盘 / macOS 菜单栏；Windows 可选开机自启。

<p align="center">
  <img src="docs/images/preview-shortcuts.png" alt="Windows 设置" width="46%">
  <img src="docs/images/macos-settings.png" alt="macOS 设置" width="46%">
</p>

## 使用教程

### 1 · 安装

**Windows**

1. 从 [Releases](https://github.com/Akina2566/float-translate/releases/latest) 下载 ZIP，解压到固定目录。
2. 双击 `FloatTranslate.exe`，保留旁边的 `FloatTranslate.exe.config`。

**macOS**

```bash
cd macos
xcode-select --install        # 首次需要命令行工具
./build.sh                    # 生成 dist/浮译.app
open "dist/浮译.app"
```

也可以直接下载 Release 里的 `FloatTranslate-macOS.zip`，解压后把 `浮译.app` 拖进「应用程序」。

首次打开如果被 Gatekeeper 拦截：右键 → 打开，或在终端执行 `xattr -dr com.apple.quarantine "浮译.app"`。

### 2 · 授权

**Windows** 无需额外授权，划词依赖目标程序自身的复制功能。

**macOS** 需要两项系统授权，在「系统设置 › 隐私与安全性」里打开，授权后重启应用：

| 用途 | 授权项 |
| --- | --- |
| 读取选中文字（模拟 ⌘C） | 辅助功能（部分系统显示为「设备控制和数据访问」） |
| 框选截图 | 屏幕录制（部分系统显示为「录屏与系统录音」） |

浮窗出现权限提示时，点「打开授权设置」会直接跳到对应面板。

### 3 · 连接模型

打开设置（Windows 双击托盘图标，macOS 点菜单栏气泡图标 → 打开设置）：

1. **API 地址**：OpenAI 兼容服务的地址，例如 `https://api.openai.com/v1`，会自动补全 `/chat/completions`。
2. **API Key**：粘贴密钥。Windows 用 DPAPI 加密保存，macOS 存在钥匙串，都不写入明文配置。
3. **文字模型 / 视觉模型**：视觉模型用于截图翻译，必须支持图片输入；留空时用文字模型。
4. **翻译偏好 / 截图排版要求**：按需填写，留空即用默认规则。
5. 点 **测试连接**（向文字模型发一次小额请求），成功后点 **保存并应用**，设置和快捷键立即生效。

### 4 · 日常使用

| 操作 | Windows | macOS |
| --- | --- | --- |
| 选中文字翻译 | `Ctrl + Alt + T` | `⌥Q` |
| 框选截图翻译 | `Ctrl + Alt + S` | `⌥W` |
| 取消框选 | `Esc` | `Esc` |
| 设置页手动翻译 | `Ctrl + Enter` | — |

浮窗出现后：

- **复制译文** / **原文**：查看或复制内容
- **追问**：输入问题后回车，多轮对话保留在浮窗里
- **置顶**：切换是否始终在最前
- **重试**：重新请求译文
- **关闭**：点关闭按钮或按 `Esc`

<p align="center">
  <img src="docs/images/macos-capture.png" alt="macOS 截图翻译" width="46%">
  <img src="docs/images/macos-history.png" alt="macOS 历史记录" width="46%">
</p>

软件不附带 API 密钥或免费额度，API 调用由你配置的服务处理并按其规则计费。截图与文字模型共用同一个 API 地址和密钥；截图模型必须支持 PNG Base64 `image_url` 输入。

## 平台对照

| | Windows | macOS |
| --- | --- | --- |
| 常驻位置 | 系统托盘 | 菜单栏 |
| 划词 / 截图快捷键 | `Ctrl + Alt + T` / `Ctrl + Alt + S` | `⌥Q` / `⌥W` |
| 毛玻璃 | Acrylic（Win11 22H2+），否则浅色背景 | 系统材质 |
| 手动缩放浮窗 | 支持 | 不支持（自动调整） |
| 配置与历史 | `%LOCALAPPDATA%\FloatTranslate` | `~/Library/Application Support/FloatTranslateMac` |
| API Key | DPAPI 加密 | 钥匙串 |
| 开机自启 | 支持 | 支持 |
| 运行环境 | Windows 10/11 x64，.NET Framework 4.8 | macOS 12 及以上 |

划词依赖目标程序的复制功能；特殊控件、受保护内容和高权限窗口可尝试截图，部分受保护内容也可能无法截图。远程 API 必须使用 HTTPS，本机服务可使用 `http://localhost` 或 `http://127.0.0.1`；macOS 版另外允许 Tailscale（`*.ts.net`、100.64.0.0/10）与内网地址使用 http。

## 从源码构建

**Windows**

```powershell
git clone https://github.com/Akina2566/float-translate.git
cd float-translate
powershell -NoProfile -ExecutionPolicy Bypass -File .\build.ps1
```

构建脚本使用系统 .NET Framework 的 C# 编译器及 WPF 程序集，生成根目录的 `FloatTranslate.exe`。不需要 .NET SDK、NuGet、Electron 或 Python。

**macOS**

```bash
git clone https://github.com/Akina2566/float-translate.git
cd float-translate/macos
./build.sh
```

脚本执行 `swift build -c release`，组装 `dist/浮译.app` 并做 ad-hoc 签名。

```text
Source/                 Windows 版 C# 代码与 WPF 主题/界面
macos/                  macOS 版 Swift 源码与构建脚本
docs/                   使用说明和示例图片
app.ico                 Windows 应用与托盘图标
app.manifest            Windows 权限与 DPI 声明
FloatTranslate.exe.config
build.ps1               Windows 构建入口
```

## 自检

两个版本都带离线自检，使用临时测试密钥和本机模拟 API，不调用真实第三方模型：

```powershell
.\FloatTranslate.exe --self-test "$PWD\self-test-report.txt"
.\FloatTranslate.exe --ui-test "$PWD\ui-test-report.txt"
```

```bash
"dist/浮译.app/Contents/MacOS/FloatTranslateMac" --selftest ~/Desktop/浮译自检.txt
"dist/浮译.app/Contents/MacOS/FloatTranslateMac" --preview /tmp/浮译预览
```

自检覆盖端点规则、快捷键注册、错误密钥提示、测试连接、划词翻译、连续两轮追问、截图翻译与带图追问；报告只记录密钥是否存在与长度，不写出密钥本身。

实际模型的能力、额度、网络连接和第三方程序的划词/截图兼容性仍需在使用环境中验证。

## 数据与隐私

- 配置和历史保存在本机，API Key 加密存储（Windows DPAPI / macOS 钥匙串），历史记录最多 100 条且不保存截图。
- 截图仅在本次请求的内存中使用，文字和图片只发往配置的 API。
- 没有遥测，也没有上传历史记录的后台服务；启动时不会自动发送模型请求。
- 仓库不包含个人 API Key、运行时配置或翻译历史，`.gitignore` 已排除这些数据和构建产物。

## License

[MIT](LICENSE)
