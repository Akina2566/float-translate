<div align="center">

# 浮译 · Float Translate

选中文字或框选屏幕，译文出现在鼠标旁边的毛玻璃小浮窗里，可以就地继续追问。

<p>
  <img src="https://img.shields.io/github/v/release/Akina2566/float-translate?style=flat-square&color=1F232C&label=release" alt="release">
  <img src="https://img.shields.io/badge/platform-Windows%2010%2F11%20%C2%B7%20macOS%2012%2B-1F232C?style=flat-square" alt="platform">
  <img src="https://img.shields.io/badge/API-OpenAI%20Chat%20Completions-1F232C?style=flat-square" alt="api">
  <img src="https://img.shields.io/badge/languages-%E7%AE%80%E4%B8%AD%20%C2%B7%20%E7%B9%81%E4%B8%AD%20%C2%B7%20English%20%C2%B7%20%E6%97%A5%E6%9C%AC%E8%AA%9E-1F232C?style=flat-square" alt="languages">
  <img src="https://img.shields.io/badge/license-MIT-1F232C?style=flat-square" alt="license">
  <img src="https://img.shields.io/badge/telemetry-none-1F232C?style=flat-square" alt="no telemetry">
</p>

<p>
  <img src="docs/images/preview-popup.png" alt="Windows 浮窗" width="46%">
  <img src="docs/images/macos-popup.png" alt="macOS 浮窗" width="46%">
</p>

</div>

---

## 边翻译边提问

读外文资料时，最常卡住的不是整句，而是某个专业名词、某种语法结构、或者一句话到底用了什么语气。浮译的**追问**就是为这个场景做的：译文出来后直接在浮窗里提问，回答会带上原文、译文和此前的对话上下文。

- 「这个术语在这里指什么？」——解释专业名词和行业用法
- 「为什么用虚拟语气？」——讲语法结构和写作意图
- 「有没有更口语的说法？」——给出不同语域的替代表达
- 「这句和上一句什么关系？」——结合上下文说明

截图翻译的追问会重新附带原图，所以可以直接问「图片里这段是哪个版本的说明」这类问题。

## 功能

| 分类 | 内容 |
| --- | --- |
| **翻译** | 划词翻译（读完自动还原剪贴板）、框选截图翻译（`Esc` 取消，截图只在内存中）、多轮追问、翻译偏好、截图排版按原图逐行对齐 |
| **浮窗** | 按文本长度自适应宽高、超长译文滚动显示、复制译文、展开原文、置顶、重试、关闭即取消请求 |
| **设置** | 自定义 API 地址与密钥、文字模型与视觉模型、追问思考强度、快捷键录制与冲突检测、本地历史（最多 100 条，不存截图） |
| **常驻** | Windows 托盘 / macOS 菜单栏，不占任务栏和 Dock，可选开机自启 |

两个版本都没有第三方依赖，也不含任何遥测：原文、译文和截图只发送给你自己配置的 API 地址。

<p align="center">
  <img src="docs/images/preview-shortcuts.png" alt="Windows 设置" width="46%">
  <img src="docs/images/macos-settings.png" alt="macOS 设置" width="46%">
</p>

## 使用教程

### 1 · 安装

**Windows** — 从 [Releases](https://github.com/Akina2566/float-translate/releases/latest) 下载 ZIP，解压到固定目录，双击 `FloatTranslate.exe`，保留旁边的 `FloatTranslate.exe.config`。

**macOS** — 下载 Release 里的 `FloatTranslate-macOS.zip`，解压后把 `浮译.app` 拖进「应用程序」。或者从源码构建：

```bash
cd macos
xcode-select --install        # 首次需要命令行工具
./build.sh                    # 生成 dist/浮译.app
open "dist/浮译.app"
```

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

浮窗出现后：**复制译文**、**原文**、**追问**（回车发送，多轮对话保留在浮窗里）、**置顶**、**重试**、**关闭**（或按 `Esc`）。

<p align="center">
  <img src="docs/images/preview-history.png" alt="Windows 历史记录" width="46%">
  <img src="docs/images/macos-history.png" alt="macOS 历史记录" width="46%">
</p>

软件不附带 API 密钥或免费额度，API 调用由你配置的服务处理并按其规则计费。截图与文字模型共用同一个 API 地址和密钥；截图模型必须支持 PNG Base64 `image_url` 输入。

## 平台对照

| | Windows | macOS |
| --- | --- | --- |
| 源码目录 | `Source/`（仓库根目录） | `macos/` |
| 技术栈 | C# + WPF，.NET Framework 4.8 | Swift + AppKit，SPM 工程 |
| 常驻位置 | 系统托盘 | 菜单栏 |
| 毛玻璃 | Acrylic（Win11 22H2+），否则浅色背景 | 系统材质 |
| 手动缩放浮窗 | 支持 | 不支持（自动调整） |
| 配置与历史 | `%LOCALAPPDATA%\FloatTranslate` | `~/Library/Application Support/FloatTranslateMac` |
| API Key | DPAPI 加密 | 钥匙串 |
| 运行环境 | Windows 10/11 x64 | macOS 12 及以上 |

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
