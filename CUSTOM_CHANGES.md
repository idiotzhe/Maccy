# Maccy 自定义修改记录（给 AI 复现用）

本文档记录当前项目相对于上游 Maccy 的所有自定义修改，方便下次上游更新后直接提供给 AI 重新应用并构建部署。

---

## 一、功能目标

为 Maccy 增加**窗口置顶（Always on Top）与置顶直接粘贴**功能：

1. 顶部工具栏增加「窗口置顶」图钉按钮（状态在关闭窗口后保留，不持久化到重启）。
2. 置顶后窗口失去焦点不自动关闭，始终浮在最前；首次点击面板内记录时直接触发选择（不吞点击）。
3. 置顶状态下点击记录：
   - 释放面板键盘焦点并保持窗口不关闭；
   - **仅临时写入系统剪贴板**并延迟 50ms 发送 ⌘V 直接粘贴到前台应用光标处；
   - **不触发复制提示音、不重新写入/重排历史记录**，约 250ms 后自动恢复原来的系统剪贴板内容（若期间有外部新复制则不覆盖）。
4. 置顶状态下（面板处于非 key window 状态）鼠标悬停在记录上能正常显示蓝色高亮；点击不同记录时高亮不会先闪回第一条记录。
5. 置顶状态下点击某条记录后，为该记录显示「上次点击」标识（左侧竖条 + 浅色底色 + 右侧 ✓ 图标），在取消置顶或关闭窗口时自动清除。
6. 拖拽搜索框左侧的 `Maccy` 标题可直接拖动窗口（支持菜单栏弹出位置及置顶非 key 状态下的首次拖拽）。

---

## 二、代码修改清单

### 1. 置顶状态与焦点管理

- **`Maccy/Observables/Popup.swift`**
  - 新增 `var isPinned = false`（仅内存保留，不持久化）。
  - 新增 `prepareForSelection()`：未置顶时调用 `close()`；置顶时调用 `AppState.shared.appDelegate?.panel.releaseKeyboardFocus()` 并 `reset()`，保持窗口显示。
- **`Maccy/FloatingPanel.swift`**
  - 新增 `releaseKeyboardFocus()`：通过 `orderOut(nil)` + `orderFrontRegardless()` 释放键盘焦点给前台应用，同时保持悬浮面板可见。
  - 重写 `sendEvent(_:)`：当 `event.type == .leftMouseDown && AppState.shared.popup.isPinned && !isKeyWindow` 时先调用 `makeKey()`，避免 SwiftUI 手势把第一次点击消耗在激活窗口上。
  - `windowDidResignKey(_:)`：置顶时调用 `AppState.shared.popup.reset()`。
  - `resignKey()`：增加 `&& !AppState.shared.popup.isPinned`，置顶时失焦不自动关闭窗口。

### 2. 顶部置顶按钮与多语言文案

- **`Maccy/Views/HeaderView.swift`**
  - 在搜索栏右侧、预览按钮左侧增加 `ToolbarButton`，点击切换 `appState.popup.isPinned`，图标为 `pin.fill` / `pin`（`accessibilityIdentifier("pin-window")`）。
- **多语言文案**：
  - `Maccy/Views/en.lproj/PreviewItemView.strings`：
    - `"PinWindow" = "Keep window on top";`
    - `"UnpinWindow" = "Stop keeping window on top";`
  - `Maccy/Views/zh-Hans.lproj/PreviewItemView.strings`：
    - `"PinWindow" = "窗口置顶";`
    - `"UnpinWindow" = "取消窗口置顶";`
  - `Maccy/Views/zh-Hant.lproj/PreviewItemView.strings`：
    - `"PinWindow" = "視窗置頂";`
    - `"UnpinWindow" = "取消視窗置頂";`

### 3. 置顶临时粘贴（不污染剪贴板与历史）

- **`Maccy/Clipboard.swift`**
  - 新增状态字段：`savedPasteboardItems`、`transientPasteChangeCount`、`pasteWorkItem`、`restoreWorkItem`。
  - 拆分 `writeToPasteboard(_:removeFormatting:)` 供 `copy` 与 `pasteTemporarily` 复用；`copy` / `copyInMaccy` 调用前先执行 `cancelPendingRestore()`。
  - 新增 `pasteTemporarily(_:removeFormatting:restoreDelay:paste:)`：
    - 仅在 `savedPasteboardItems == nil || pasteboard.changeCount != transientPasteChangeCount` 时快照当前剪贴板（兼容连续快速点击与中途外部复制）；
    - 写入目标记录后立即同步 `changeCount = pasteboard.changeCount` 与 `transientPasteChangeCount = changeCount`，跳过 `Notifier.notify` 与 `checkForChangesInPasteboard()`，避免历史重排/重复记录；
    - 调用 `paste()` 后，延迟 250ms 在 `pasteboard.changeCount == expectedChangeCount` 时通过 `restorePasteboard(_:)` 恢复原剪贴板并同步 `changeCount`。
  - 修改 `paste()`：无论是否置顶，统一通过 `DispatchQueue.main.asyncAfter(deadline: .now() + 0.05)` 延迟 50ms 再调用 `postPasteEvent()`，等待 WindowServer 在窗口关闭或释放焦点后将键盘焦点交还给前台应用。
  - `sync()`：若置顶且面板已展示，在 `NSApp.hide(self)` 后执行 `NSApp.unhideWithoutActivation()` + `panel.orderFrontRegardless()` 保持面板可见。
- **`Maccy/Observables/History.swift`**
  - `select(_:flags:paste:)`：先调用 `AppState.shared.popup.prepareForSelection()`；在 `AppState.shared.popup.isPinned == true` 且触发默认点击 / `.paste` / `.pasteWithoutFormatting` 时，改为调用 `Clipboard.shared.pasteTemporarily(...)`（`Cmd+点击` 的 `.copy` 仍走 `Clipboard.shared.copy`）。

### 4. 置顶状态下的悬停与高亮修复

- **`Maccy/Views/HoverSelectionModifier.swift`**
  - 将 SwiftUI `.onHover` 替换为基于 `NSViewRepresentable` 的 `NSTrackingArea`（`[.activeAlways, .inVisibleRect, .mouseEnteredAndExited]`），使置顶面板在非 key window 时仍能响应鼠标悬停切换蓝色高亮。
- **`Maccy/Views/MouseMovedViewModifer.swift`**
  - 将 `NSTrackingArea.Options` 中的 `.activeInKeyWindow` 改为 `.activeAlways`。
- **`Maccy/Views/HistoryItemView.swift`**
  - `performSelect()` 非多选分支中先调用 `appState.navigator.selectWithoutScrolling(id: item.id)`。
- **`Maccy/Views/HistoryListView.swift`**
  - `.onChange(of: scenePhase)`：
    - `scenePhase == .active` 时，仅在 `!appState.popup.isPinned || appState.navigator.leadSelection == nil` 才重置 `isKeyboardNavigating = true` 并选中第一条，避免点击置顶窗口时蓝色背景先闪回第一条；
    - `scenePhase != .active` 时，仅在 `!appState.popup.isPinned` 才设置 `isKeyboardNavigating = true`。

### 5. 置顶「上次点击记录」视觉标识

- **`Maccy/Observables/Popup.swift`**：新增 `lastPinnedSelectedItemId: UUID?`，并在 `isPinned` 的 `didSet` 中当取消置顶时自动清零。
- **`Maccy/FloatingPanel.swift`**：在 `close()` 中清空 `appState.popup.lastPinnedSelectedItemId = nil`（`releaseKeyboardFocus()` 不清除）。
- **`Maccy/Observables/History.swift`**：在 `select(_:flags:paste:)` 中，置顶状态下选中记录时更新 `AppState.shared.popup.lastPinnedSelectedItemId = item.id`。
- **`Maccy/Views/HistoryItemView.swift`**：将 `isLastClicked: appState.popup.isPinned && appState.popup.lastPinnedSelectedItemId == item.id` 传入 `ListItemView`。
- **`Maccy/Views/ListItemView.swift`**：新增 `isLastClicked: Bool = false`，绘制左侧 3pt 圆角竖条（`.overlay(alignment: .leading)`）、未悬停时的浅色底色（`Color.accentColor.opacity(0.14)`）以及右侧 `checkmark` 图标（悬停选中时自动反白）。

### 6. 拖拽 `Maccy` 标题拖动窗口

- **`Maccy/FloatingPanel.swift`**：新增 `WindowTitleDraggable` 协议与 `beginTitleDrag(with:)`，并在 `isMovable` 中允许标题拖拽及置顶状态下移动窗口；拖拽结束后调用 `saveWindowPosition()`。
- **`Maccy/Views/ListHeaderView.swift`**：为 `Text("Maccy")` 叠加透明 `WindowDragHandle`（`NSViewRepresentable`，`acceptsFirstMouse` 返回 `true`，`mouseDown` 调用 `beginTitleDrag(with:)` / `performDrag(with:)`）。

### 7. 单元测试

- **`MaccyTests/SharedStateTests.swift`**：`WindowPinTests`（验证置顶释放焦点后仍可见且保留 `lastPinnedSelectedItemId`、`panel.close()` 与取消置顶均自动清除 `lastPinnedSelectedItemId`、非置顶失焦自动关闭）。
- **`MaccyTests/HistoryTests.swift`**：`selectionPasteAction` 与 `pinnedPasteRestoresClipboardAndPreservesHistory`（验证置顶粘贴行为、`lastPinnedSelectedItemId` 更新逻辑、剪贴板自动恢复与历史顺序不变）。

---

## 三、日常拉取上游更新的 Git 工作流

本项目已接入上游 `p0deje/Maccy` 的 Git 历史，采用 **双远程 + `rebase` 定制分支** 架构：

- `upstream`：`https://github.com/p0deje/Maccy.git`（原作者上游，已禁用 push）
- `origin`：`git@github.com:idiotzhe/Maccy.git`（个人 GitHub Fork）
- `master`：纯净上游镜像分支
- `custom`：承载所有定制修改的分支

### 一键同步上游并构建部署（推荐）

```bash
# 拉取上游更新 -> rebase 保留定制修改 -> 跑单测 -> 编译签名 -> 替换 /Applications/Maccy.app
./scripts/sync_and_build.sh

# 同步构建并同步推送到自己的 GitHub Fork
./scripts/sync_and_build.sh --push

# 仅本地测试、编译并替换（不同步上游）
./scripts/sync_and_build.sh --build-only
```

若 `rebase` 时遇到极少数行冲突，脚本会暂停并提示冲突文件；解决冲突后执行 `git add <文件> && git rebase --continue`，再运行 `./scripts/sync_and_build.sh --build-only` 即可。

---

## 四、手动构建、签名与替换命令

```bash
# 1. 运行相关单元测试
xcodebuild test -project Maccy.xcodeproj -scheme Maccy \
  -only-testing:MaccyTests/SharedStateTests \
  CODE_SIGN_IDENTITY="-" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO DEVELOPMENT_TEAM=""

# 2. 构建 Release 版本
xcodebuild build -project Maccy.xcodeproj -scheme Maccy -configuration Release \
  CODE_SIGN_IDENTITY="-" CODE_SIGNING_REQUIRED=NO DEVELOPMENT_TEAM="" \
  -derivedDataPath /tmp/MaccyBuild

# 3. 退出旧进程、替换、统一 deep ad-hoc 签名（避免 Sparkle.framework Team ID 不一致导致启动闪退）并启动
osascript -e 'tell application "Maccy" to quit' 2>/dev/null || true
pkill -x Maccy 2>/dev/null || true
rm -rf /Applications/Maccy.app
ditto /tmp/MaccyBuild/Build/Products/Release/Maccy.app /Applications/Maccy.app
rm -rf /tmp/MaccyBuild
codesign --force --deep --sign - /Applications/Maccy.app
open /Applications/Maccy.app
```

> **辅助功能权限提示**：每次重新 ad-hoc 签名后，如无法自动粘贴，可执行 `tccutil reset Accessibility org.p0deje.Maccy` 并在「系统设置 -> 隐私与安全性 -> 辅助功能」中重新添加 `/Applications/Maccy.app`。
>
> **偏好设置提示**：`codesign --force --deep --sign -` 不带 `--entitlements` 会以非沙盒方式运行（读写 `~/Library/Preferences/org.p0deje.Maccy.plist` 而非 `~/Library/Containers/org.p0deje.Maccy/...`）。如未置顶时点击仅复制不自动粘贴，请在 Maccy「通用设置」中勾选「自动粘贴」（或执行 `defaults write ~/Library/Preferences/org.p0deje.Maccy.plist pasteByDefault -bool true`）。
