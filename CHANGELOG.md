# Changelog

## 0.1.5 — 2026-12-20

- 新命令：`scroll --x N --y N --amount N [--horizontal]`（滚轮，正数向上/右）、`drag --x1 N --y1 N --x2 N --y2 N [--steps 12]`、`waitfor --text <文字> [--timeout 5000] [--window|--region] [--exact]`（轮询等文字出现）
- `act` 新增 `scroll` / `drag` 两个 op
- `mouse_event` 的 dwData 参数改成 int（滚轮 delta 需要负值）
- 小坑记一下：Win11 记事本会恢复上一次的多个标签页，测试前要清理残留 notebook 进程，否则激活后焦点可能不在编辑区（曾把粘贴内容送进开始菜单搜索框）

## 0.1.4 — 2026-12-20（她第四轮）

- `--exact` 改为走 `H-ExactMatch`（lib/core.ps1）：去空白后全等；或只差行首 ≤3 个非中文字符的噪声（图标被 OCR 认成数字/字母，比如「0 小湛（第1轮对话）」）。`click --text` 和 `act` 的 `ocrclick` 共用

## 0.1.3 — 2026-12-20（她第三轮）

- `click --text` / `act` 的 `ocrclick`：加 `--nth N`（多命中按 y 排后取第 N 个，默认 0）和 `--region x,y,w,h`（只在指定矩形内截图+OCR）
- `click --text` 第一次 OCR 没命中时自动重试一次（等 250ms 重截重认），应对偶发漏字/带噪声
- 备注：同名窗口靠 `--index`；`--exact` 挡不住两份一模一样的文字，要靠 `--nth` 或 `--region`

## 0.1.2 — 2026-12-20（按她第二轮反馈）

- `elevated` 改正：不再用「OpenProcess 打不开 = 高权限」（同一用户的管理员进程照样能打开，会假阴性）；改用 `OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION)` → `OpenProcessToken(TOKEN_QUERY)` → `GetTokenInformation(TokenElevation=20)` 读 `TokenIsElevated`；读不到返回 `unknown`
- `click --text` 加 `--exact`（去空格后整行相等才算命中）；多命中时按 y 排序打印全部候选，并点最上面那个
- `act` 的 `ocrclick` 也支持 `exact`，命中按 y 排序

## 0.1.1 — 2026-12-20（按她的反馈）

- `uia`：窗口最小化时 `BoundingRectangle` 是 ±Infinity 不再把整棵树剪掉；返回值改成对象 `{found, matchedCount, matches, index, rows}`；区分 `NO WINDOW` / `WINDOW FOUND, no visible controls` / `MULTIPLE (...)`
- 支持 `--index N`（uia / activate / click --control），多匹配时打印候选清单
- `click --text --window <子串>`：只在窗口 rect 内截图 + OCR（`H-WindowRect` / `H-ShotRegion`），坐标换算回全屏
- `act`：`ocrclick` 支持 `window`；`uia-click` 支持 `index`，depth 默认 8
- 新命令 `elevated --window <子串>`：探测目标窗口是否管理员权限（UIPI 会静默吞掉非提权进程的按键）
- `tests/run.ps1` 加 BOM 扫描：所有 `.ps1` 必须 UTF-8 with BOM

## 0.1.0 — 2026-12-20

首版。把原来散在 `xiaozhan\hands\` 的四个脚本收成项目：

- `hands.ps1` 统一入口，子命令：shot / windows / activate / click / move / type / key / wait / uia / ocr / act
- `lib/core.ps1` 底层：物理像素 DPI 感知、鼠标点击、剪贴板粘贴、SendKeys、截图、找窗口
- `lib/uia.ps1` UIAutomation 控件树、按控件名找
- `lib/ocr.ps1` WinRT `Windows.Media.Ocr`，中文去空格匹配，返回带坐标的文字行
- `lib/act.ps1` 批量动作：wait / activate / click / move / paste / key / uia-click / ocrclick / shot
- `tests/run.ps1` 5 项自测：help / windows / shot / ocr / notepad 往返
- 全文件 UTF-8 with BOM（PS 5.1 必需；无 BOM 时中文注释会破坏 WinRT 类型解析）

已知问题：

- Electron 窗口的 UIA 控件树为空（只到窗口层）
- OCR 对深底小字不可靠
