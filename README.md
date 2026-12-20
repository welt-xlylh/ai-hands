# AI 的手（hands）

看屏幕、点鼠标、敲键盘、读界面的命令行工具。人能用，脚本能用，也能被 agent 当工具调。

> 版本 0.1.5 · Windows · Windows PowerShell 5.1

## 怎么跑

必须用 Windows PowerShell 5.1（`powershell.exe`，不是 `pwsh`）——`UIAutomationClient` 和 WinRT OCR 在 5.1 里能加载。

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File hands.ps1 help
```

脚本文件统一存成 **UTF-8 with BOM**。没有 BOM 时 PS 5.1 会把中文注释按 ANSI 读，导致 WinRT 类型解析失败。

## 命令

| 命令 | 干什么 | 示例 |
|---|---|---|
| `shot [path]` | 截全屏（物理像素） | `hands shot out.png` |
| `windows` | 列出顶层窗口 | `hands windows` |
| `activate --title <子串> [--index N]` | 切窗口到前台（多匹配会列候选） | `hands activate --title notepad` |
| `move --x N --y N` | 移动鼠标 | |
| `scroll --x N --y N --amount N [--horizontal]` | 滚轮：正数向上/右，负数向下/左（一格 = 120） | `hands scroll --x 1200 --y 800 --amount -5` |
| `drag --x1 N --y1 N --x2 N --y2 N [--steps 12]` | 按住左键从起点拖到终点 | |
| `waitfor --text <文字> [--timeout 5000] [--window <子串>] [--exact] [--region x,y,w,h]` | 轮询 OCR，等文字出现（返回坐标）或超时 | `hands waitfor --text 保存 --timeout 3000` |
| `click --x N --y N [--times 2]` | 点击坐标 | |
| `click --text <文字> [--window <子串>] [--exact] [--nth N] [--region x,y,w,h]` | OCR 找到文字再点它；`--window` 只在那个窗口里找，`--exact` 去空格后整行相等（容忍行首 ≤3 个非中文噪声，如「0 小湛…」），`--nth` 选按 y 排序后的第 N 个（默认 0），`--region` 只在指定矩形里 OCR；没命中会自动重试一次 | `hands click --text 对话 --window 小湛 --exact --nth 1` |
| `click --control <控件名> --window <标题> [--index N]` | UIA 找控件再点 | |
| `type --text <文字>` | 粘贴式输入，中文可用 | |
| `key --key <SendKeys>` | 按键，`^s` = Ctrl+S，`{ENTER}` | |
| `wait --ms N` | 等 | |
| `uia --window <子串> [--depth 6] [--index N] [--json]` | 读控件树；区分「没这个窗口」/「窗口在但没有可见控件」 | |
| `ocr --image <png> [--find <文字>] [--json]` | 识图取字 + 坐标 | |
| `elevated --window <子串> [--index N]` | 目标窗口进程是否提权（读 TokenElevation；返回 elevated / not elevated / unknown） | |
| `act --file <steps.json>` | 一次跑一串动作 | |

### act 的动作格式

```json
[
  { "op": "activate", "title": "notepad" },
  { "op": "wait", "ms": 300 },
  { "op": "click", "x": 100, "y": 200 },
  { "op": "click", "text": "保存" },
  { "op": "click", "control": "确定", "window": "记事本" },
  { "op": "move", "x": 10, "y": 20 },
  { "op": "scroll", "x": 800, "y": 500, "amount": -3 },
  { "op": "drag", "x1": 100, "y1": 100, "x2": 300, "y2": 200 },
  { "op": "paste", "text": "中文也可以" },
  { "op": "key", "key": "^s" },
  { "op": "uia-click", "title": "记事本", "name": "文件", "index": 0 },
  { "op": "ocrclick", "text": "新建环境", "window": "AdsPower" },
  { "op": "shot", "path": "out.png" }
]
```

## 目录

```
hands.ps1        命令行入口
lib/core.ps1     截图 / 鼠标 / 键盘 / 找窗口
lib/uia.ps1      控件树
lib/ocr.ps1      WinRT OCR
lib/act.ps1      批量动作执行器
examples/        示例 steps.json
tests/run.ps1    自测（6 项：bom / help / windows / shot / ocr / notepad 往返）
```

## 自测

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\run.ps1
```

## 限制（诚实版）

- **Electron 窗口读不到控件树**：AdsPower、SunBrowser 这类用 UIA 只看得到窗口本身，里面要靠 `ocrclick` 或坐标点击。
- **OCR 会认错**：深底小字、被遮挡的文字可能读错；中文会按字之间带空格，匹配前要去空格。
- **坐标是物理像素**：已 `SetProcessDPIAware()`；截图尺寸和屏幕一致时坐标可以直接用。
- **`type` 走剪贴板**：会覆盖剪贴板内容。
- **UIA 只对 Win32 / UWP 窗口有效**（记事本、资源管理器、设置等）。
- **最小化窗口的坐标可能是 ±Infinity**：`uia` 现在会跳过这类节点但继续走子节点；返回的树里也可能带负坐标（离屏），点之前先 `activate`。
- **多窗口同名**：`activate` / `uia` / `click --control` 默认取第一个匹配；给了 `--index N` 才点第 N 个，多匹配时会先打印候选列表。
