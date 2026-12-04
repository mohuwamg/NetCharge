# NetCharge

NetCharge 是用 Swift 编写的 macOS 菜单栏工具：菜单栏以红点和蓝点分别显示上传、下载速度；点击后可检测内网 IP、查看电池状态、设置充电上限，以及防止底部程序坞随鼠标移到其他显示器。

## 系统要求

- macOS 13 或更新版本的 Apple Silicon MacBook。
- 充电控制会优先使用固件的 `bfF0`、`bfD0`、`bfE0` SMC 键；若系统限制这些键，则在支持的 Mac 上使用 macOS 自带的充电上限。网速显示不依赖充电控制。

## 安装

### 下载 DMG

1. 从 [GitHub Releases](https://github.com/mohuwamg/NetCharge/releases/latest) 下载最新的 `NetCharge-macOS-arm64.dmg`，双击打开。
2. 如果已运行旧版本，先在菜单栏面板中点击「退出 NetCharge」。把 DMG 中的 `NetCharge.app` 拖到「Applications」文件夹；Finder 提示时选择「替换」。
3. 从「应用程序」打开 NetCharge。它只显示在菜单栏，不显示 Dock 图标。无需安装 Xcode、Swift 或 Git。

重复打开 NetCharge 时，已有实例继续运行，新启动的进程会自动退出，菜单栏只保留一个网速显示。

Release 也保留 `NetCharge-macOS-arm64.zip`：解压后把 `NetCharge.app` 放入「应用程序」即可。

### 使用 Homebrew

在 Apple Silicon Mac 上安装 [Homebrew](https://brew.sh/) 后，运行：

```bash
brew tap mohuwamg/netcharge https://github.com/mohuwamg/NetCharge.git
brew install --cask mohuwamg/netcharge/netcharge
```

这里的 tap 就是本仓库，无需另外添加第三方仓库。安装完成后从「应用程序」打开 NetCharge。更新时先退出 NetCharge，再运行：

```bash
brew update
brew upgrade --cask mohuwamg/netcharge/netcharge
```

DMG、ZIP 和 Homebrew 安装的 App 都经过临时签名，**未经过 Apple 公证**。如果 macOS 阻止首次打开，请先确认下载来源，再按 [Apple 的说明](https://support.apple.com/102445) 到「系统设置 → 隐私与安全性」选择「仍要打开」。无需关闭 Gatekeeper。

每个 Release 还附有 DMG 和 ZIP 各自的 `.sha256` 校验文件，以及「本次修改」说明。`main` 分支更新后，GitHub Actions 会自动运行测试、构建 Apple Silicon 版 App、发布新 Release 并更新仓库中的 Homebrew Cask；安装包不保存在源码仓库中。

## 首次启用充电上限

1. 点击菜单栏中的网速显示，打开 NetCharge 面板。
2. 点击「安装充电控制服务」，在 macOS 弹出的授权对话框中输入管理员密码。这一步会安装 NetCharge 自带的后台服务，并在接管时停用已识别的 `batt` LaunchDaemon；不会调用 `batt` 来控制充电。更新 App 后如果看到「更新或修复充电控制服务」，也要点击一次，以替换旧版服务。
3. 在滑块上选择目标上限，点击「设置充电上限」并完成管理员授权。可直接访问 SMC 的机器支持 10%–95%（每档 5%），下限为上限减 2%；系统原生控制模式只支持 80%、85%、90%、95%，恢复充电由 macOS 决定。选择 100% 表示关闭上限。
4. 面板出现「充电上限 80%」之类的状态后，可用下面的只读命令核对控制状态：

   ```bash
   /Applications/NetCharge.app/Contents/Resources/netcharge-helper probe
   pmset -g batt
   pmset -g battlimit
   ```

   `probe` 输出中的 `active` 应为 `true`，`upperLimit` 应为所设数值。`backend` 为 `smc` 时读回 SMC 固件值；为 `native` 时使用系统充电上限，可再用 `pmset -g battlimit` 独立确认。`pmset -g batt` 用于查看当前电量和是否正在充电。菜单栏的电量百分比与控制目标可能相差几个百分点；判断是否仍在充电时，还应看「充电中」状态。

若 SMC 和系统原生控制都不可用，应用会报告错误。控制服务安装后每 60 秒核对一次上限，状态保存在 `/Library/Application Support/NetCharge/status.json`。系统原生接口属于 macOS 未公开接口，系统升级后可能变化；NetCharge 会按读回值报告结果，不会仅凭设置请求显示成功。

## 检测内网 IP

打开菜单栏面板，在「内网 IP」卡片查看本机 Wi-Fi / 以太网地址，点击「检测」立即重新读取。面板打开时每 5 秒刷新，关闭后不额外轮询 IP。多个连接会分别列出地址和接口名（如 `en0`），主网络接口优先；地址文字可选中复制。

只显示 RFC 1918 内网 IPv4：`10.0.0.0/8`、`172.16.0.0/12`、`192.168.0.0/16`。不查询公网 IP，不发送网络探测请求，不需要管理员授权；不显示 IPv6、回环、169.254 自分配地址或 VPN / 虚拟机网桥地址。没有符合条件的地址时显示「未检测到内网 IPv4」，读取失败时提示重试。

## 锁定程序坞显示器

1. 点击菜单栏网速显示，在面板下方的「目标屏幕」选择希望保留程序坞的显示器。
2. 开启「锁定程序坞显示器」。如果提示「等待辅助功能授权」，点击「授权辅助功能…」，在「系统设置 → 隐私与安全性 → 辅助功能」中允许 NetCharge；应用会自动重新检查权限。
3. 将指针移到所选屏幕底边，唤出程序坞。开启锁定不会自动搬移已经在其他屏幕上的程序坞，也不会改变主显示器。
4. 此后在其他屏幕可触发程序坞的底边，指针会向内轻移约 2–5 个逻辑点，避免普通鼠标移动触发程序坞迁移。按住 Option（⌥）临时放行；若因此将程序坞移到了其他屏幕，需要再到目标屏幕底边唤回。

仅支持系统程序坞位于「底部」时使用；位于左侧或右侧时会显示暂停状态。不需要关闭「显示器具有单独的空间」，不修改 Dock 偏好设置，也不需要安装充电服务或管理员授权。

所选显示器以系统提供的 UUID 保存。拔掉后暂停，重新接入且 UUID 相同时恢复；只有一个显示器时暂停。某些转接器、虚拟显示器或硬件变化可能使 UUID 改变，此时需要重新选择。关闭开关或退出 NetCharge 会移除事件拦截。

本功能使用公开的 Core Graphics 事件过滤接口，仅处理鼠标移动，不读取键盘输入。显示器之间可通行的公共边缘不拦截；其他屏幕最底部几行的悬停和热角可能受影响，可按住 Option 操作。点击、滚动和拖拽不被拦截，因此不保证阻止拖拽、系统切换或唤醒等所有情况下的程序坞迁移。面板状态表示拦截已启动，并非已检测到程序坞实际位置。

临时签名的 App 更新后，若系统显示已授权但无法启动锁定，可在辅助功能列表中移除旧项，再重新添加当前使用的 NetCharge.app。建议始终从同一安装位置运行。

开发验证：`swift test` 覆盖目标屏幕放行、其他屏幕底边、负坐标、屏幕顺序变化、上下排列及部分重叠公共边缘、断屏暂停。实际 Dock 行为还需要在多显示器上手动验证：自动隐藏开/关、混合缩放、拔插与睡眠唤醒、授权撤销/重新授予、Option 放行及热角操作。

## 资源消耗

菜单栏每秒读取一次网络字节计数并更新速度；网络接口每 5 秒重新选择一次，切换网络时显示可能有最多约 5 秒延迟。电池状态和控制服务状态只在面板打开时读取，之后每 5 秒更新一次。菜单栏显示值不变时不重新绘制。充电控制服务每 60 秒检查一次固件设置，已符合目标上限时不重复写入。

程序坞锁定开启时每 2 秒检查权限和运行状态，鼠标移动时只计算显示器边缘位置；关闭时不保留事件拦截或检查计时器。

## 更新

从 [GitHub Releases](https://github.com/mohuwamg/NetCharge/releases/latest) 下载新版 DMG，退出旧版 App，打开 DMG 后在 Finder 中替换「应用程序」里的 `NetCharge.app`。通过 Homebrew 安装的用户则使用上面的 `brew upgrade --cask` 命令。

替换 App 后运行以下命令更新后台服务，再启动 App，避免 App 与服务版本不一致：

```bash
sudo bash /Applications/NetCharge.app/Contents/Resources/install-helper.sh
open /Applications/NetCharge.app
```

确认 NetCharge 接管并读回原有上限后，才单独卸载 `batt`。卸载其他充电管理工具可能重置 SMC 设置；卸载后再次运行 `probe` 核对。

## 参考

- [Stats 的网络模块](https://github.com/exelban/stats/blob/d31a662624eec1fd59239ecb4142cfbac1a37d72/Modules/Net/readers.swift)：网络接口选择与累计字节计数方式。
- [batt 项目](https://github.com/charlie0129/batt)：固件控制键行为及兼容性研究。NetCharge 未复制其 GPL 源码。
