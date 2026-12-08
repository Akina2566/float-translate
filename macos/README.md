# 浮译（FloatTranslate for Mac）

菜单栏常驻的划词 / 框选截图翻译工具。选中文字按 ⌥Q，框选区域按 ⌥W，译文出现在鼠标旁的毛玻璃浮窗里，可继续追问。

- 纯 Swift + AppKit，SPM 工程，macOS 12 及以上，无第三方依赖
- 不常驻 Dock 图标，不抢焦点，不上传任何遥测
- API Key 只存 macOS 钥匙串，不写入配置文件、日志或报告
- 截图只存在于内存，翻译完成后即释放，不写入历史记录

## 1. 准备编译环境

```bash
xcode-select --install
```

首次执行会弹出命令行工具安装窗口，安装完成后确认：

```bash
swift --version
```

## 2. 构建

```bash
cd ~/Projects/FloatTranslateMac
./build.sh
```

脚本会执行 `swift build -c release`，组装 `dist/浮译.app` 并做 ad-hoc 签名，最后打印应用路径。

## 3. 首次打开（Gatekeeper）

构建产物是本地签名，首次打开可能被 Gatekeeper 拦截，任选一种方式：

- 在访达中右键 `dist/浮译.app` → 打开 → 再次点击「打开」
- 或在终端执行：

```bash
xattr -dr com.apple.quarantine "dist/浮译.app"
open "dist/浮译.app"
```

需要长期使用时，把 `浮译.app` 拖进「应用程序」即可。

## 4. 授权

首次使用两个快捷键时，系统会分别请求权限；也可以手动打开：

| 用途 | 授权项 | 打开方式 |
| --- | --- | --- |
| 读取选中文字（模拟 ⌘C） | 辅助功能 | 系统设置 → 隐私与安全性 → 辅助功能 |
| 框选截图 | 屏幕录制 | 系统设置 → 隐私与安全性 → 屏幕录制 |

也可以直接跳转到对应面板：

```bash
open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
open "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
```

按 ⌥Q / ⌥W 时如果缺少权限，浮窗会给出提示并带一个「打开授权设置」按钮，点它就能直接跳到对应面板。

授权后需要退出并重新打开浮译才会生效。列表里找不到「浮译」时，先启动一次应用再回到设置页。

**重新构建之后**：应用签名会变化，系统里旧的授权记录对新版本无效，需要重新登记一次：

1. 在「辅助功能」和「屏幕录制」两个面板里选中 `浮译.app`，点列表下方的「−」删除旧记录
2. 退出并重新打开浮译
3. 按一次 ⌥Q 或 ⌥W，在授权弹窗里点「打开系统设置」
4. 把新出现的 `浮译.app` 开关打开，再退出并重开一次浮译

不同 macOS 版本的面板名称可能不同：辅助功能可能显示为「设备控制和数据访问」，屏幕录制可能显示为「录屏与系统录音」。

## 5. 创建 API Key

浮译使用 OpenAI 兼容的 Chat Completions 接口，默认指向你自己的网关：

```
http://laptop-kr6a8cum.tail09bcbf.ts.net:18765/v1
```

- 自建网关：在网关的 API 管理页面新建一个 Key（只用于浮译，可随时吊销）
- 公共服务商：使用其开放平台生成的 Key，API 地址填写对应 `https://.../v1`

地址规则：自动补全 `/chat/completions`；`https` 不限；`http` 仅允许本机、Tailscale（`*.ts.net`、100.64.0.0/10）与内网地址，其余明文地址会被拒绝并提示改用 HTTPS。

## 6. 填写设置

启动后菜单栏出现气泡图标，点击「打开设置」：

1. **API 地址**：网关地址或完整的 `/chat/completions` 地址
2. **API Key**：粘贴密钥（保存在钥匙串，勾选「显示密钥」可核对）
3. **文字模型 / 视觉模型**：默认 `workbuddy/deepseek-v4.1-flash`，视觉模型用于框选翻译
4. **目标语言 / 源语言**：源语言保持「自动」即可
5. **追问思考强度**：跟随网关或指定 low / medium / high / max，只影响追问
6. **全局快捷键**：点击输入框后直接按下新组合键，至少包含 ⌃、⌥ 或 ⌘ 之一
7. 点击「测试连接」：会向文字模型发送一次小额请求，成功时显示模型返回的「正常」
8. 点击「保存并应用」：快捷键与设置立即生效

## 7. 使用

| 操作 | 方式 |
| --- | --- |
| 划词翻译 | 选中文字 → ⌥Q |
| 框选截图翻译 | ⌥W → 拖选区域（Esc 取消，不出现浮窗） |
| 翻译剪贴板 | 菜单栏图标 → 翻译剪贴板 |
| 历史记录 | 菜单栏图标 → 历史记录 |

浮窗按钮：

- **复制译文**：把译文写入剪贴板
- **原文 ⌄**：展开 / 收起原文（截图翻译没有原文）
- **追问**：就当前译文继续提问，多轮上下文会一起发送；截图追问会重新附带原图
- **置顶**：切换浮窗是否始终在最前
- **重试**：重新请求译文
- **关闭 / Esc**：关闭浮窗并取消进行中的请求

浮窗可拖动顶部标题区域移动；窗口宽度按文本长度自动选择（约 420 / 520 / 620 / 740），超长译文在窗口内滚动显示。

## 8. 数据与隐私

- 设置：`~/Library/Application Support/FloatTranslateMac/settings.json`
- 历史：`~/Library/Application Support/FloatTranslateMac/history.json`（最多 100 条，只记录成功的划词与手动文本翻译，不含截图）
- 密钥：macOS 钥匙串（服务 `com.akina.floattranslatemac`）
- 原文、译文、截图只发送给你自己配置的 API 地址

## 9. 自检与界面预览

```bash
# 端点规则、快捷键注册、错误密钥提示；有密钥时继续测试连接、翻译、两轮追问与截图追问
"dist/浮译.app/Contents/MacOS/FloatTranslateMac" --selftest ~/Desktop/浮译自检.txt

# 离屏渲染浮窗与设置界面（不发起任何请求）
"dist/浮译.app/Contents/MacOS/FloatTranslateMac" --preview /tmp/浮译预览
```

自检报告只记录密钥是否存在与长度，不会写出密钥本身。

## 10. 常见问题

- **提示 API Key 无效或无访问权限（HTTP 401）**：密钥与网关不匹配，重新粘贴并保存；若网关不要求鉴权，可留空。
- **无法连接 API**：确认网关进程在运行、Tailscale 已连接、地址与端口正确。
- **划词没有反应或读到空文本**：确认已授予辅助功能权限；图片、受保护内容或高权限窗口请改用 ⌥W 框选。
- **框选提示需要屏幕录制权限**：在隐私与安全性中打开屏幕录制后重启应用。
- **改了快捷键没反应**：确认两个快捷键不同且至少包含 ⌃ / ⌥ / ⌘，保存后立即生效；若与其他应用冲突，注册时会给出提示。
- **推理占用了输出额度**：模型把额度用在了推理上，缩短原文或重试即可。

## 目录结构

```
Package.swift
Info.plist                 LSUIElement、名称、ATS 例外
build.sh                   构建 + 组装 dist/浮译.app + ad-hoc 签名
Sources/FloatTranslateMac/
  main.swift               入口，支持 --selftest / --preview / --settings
  AppDelegate.swift        菜单栏、全局快捷键、翻译入口
  PopupWindow.swift        毛玻璃浮窗、追问、尺寸自适应
  MainWindow.swift         设置与历史记录窗口
  APIClient.swift          OpenAI 兼容请求、端点校验、错误提示
  SelectionReader.swift    权限检查、读取选中文字、剪贴板还原、框选截图
  HotKey.swift             Carbon 全局快捷键与录制控件
  Store.swift              设置、历史、钥匙串
  Theme.swift              玻璃材质与控件样式
  SelfTest.swift           自检
  Preview.swift            界面预览
```
