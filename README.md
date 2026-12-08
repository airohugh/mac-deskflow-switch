# mac-deskflow-switch

**English summary.** On a Mac that is the *client* of Synergy 3.4.0, the modifier-key events Synergy injects carry key code 0. Some Chinese input methods read key code 0 as the "a" key, so tapping Shift to toggle Chinese/English stops working on the client. Deskflow 1.27.0 sets the key code and fixes Shift; Caps Lock is still not fixed (the client drops it). This repo has a switch/rollback script between Synergy and Deskflow on two Macs, Deskflow config templates, a login LaunchAgent template, and a tiny listen-only event tap to see what your KVM software actually injects. Personal project, no guaranteed response time.

---

> **个人项目，不保证响应。** 有问题欢迎提 issue，但没有响应时限承诺。安全问题见 [SECURITY.md](SECURITY.md)。

## 症状

两台 Mac 共享一套键鼠（键鼠接在「服务端」那台，用它控制「客户端」）。在客户端上用中文输入法时：

- 单按 Shift 不再切换中英文；
- 按 Caps Lock 后打字仍出中文候选，而不是直接出英文大写。

同一个输入法、同样的设置，在服务端本机上按这两个键都正常。

## 根因

**Shift：Synergy 3.4.0 注入修饰键时键码为 0。** 在客户端跑 [`tools/tap.swift`](tools/tap.swift)（只监听的 CGEventTap）可以看到：服务端本机按左 Shift 是 `flagsChanged kc=56`，而客户端收到的 Synergy 注入事件是 `kc=0`。macOS 上 a 键的键码就是 0，有的中文输入法据此把它当成 a 键，Shift 切换就失效了。Deskflow 上游源码里有一句对应的注释（[`OSXKeyState.cpp` 第 651–652 行，v1.27.0](https://github.com/deskflow/deskflow/blob/v1.27.0/src/lib/platform/OSXKeyState.cpp#L651-L652)）：

> `keyCode` must be set for all event types (including modifier key press); the default zero value is interpreted as the 'a' key by some input methods (e.g. Chinese).

换成 Deskflow 1.27.0 后，客户端上 Shift 切换恢复正常（实测）。

示意输出（为说明而编写，不是真实日志）：

```
TAP_OK
12:00:01.120 type=12 kc=0 flags=0x20002 srcState=1 srcPid=0     <- 修饰键事件，但键码是 0
12:00:01.180 type=12 kc=0 flags=0x100 srcState=1 srcPid=0
```

`type` 12 是 flagsChanged，10、11 是按下、抬起。

**Caps Lock：Deskflow 1.27.0 也没修好。** 客户端的 [`KeyState::isIgnoredKey`](https://github.com/deskflow/deskflow/blob/v1.27.0/src/lib/deskflow/KeyState.cpp#L983-L994) 直接丢弃 CapsLock，大写只在按每个字母时按修饰位临时合成，客户端的「大写锁定」状态从不常驻，依赖它直出英文的输入法就不会切过去。按源码看，配置项 `halfDuplexCapsLock` 起作用之前这个键就被丢弃了，所以改配置救不了（这一条是读源码得出的，没有改配置实测）。变通办法：先按 Shift 切到英文，再按 Caps。

**没测过的**：Synergy 3.6.x 有没有修这个问题，没测，不下结论。

**怎么确认不是输入法设置的问题**：两台用同一个输入法、同一账号同步设置，服务端本机按键正常，就说明不是设置。有的输入法把设置存在自己的私有目录里，旁边就是账号登录信息；本仓不提供读取它的脚本。

## 里面有什么

| 文件 | 用途 |
|---|---|
| `kvm-switch.sh` | 在客户端跑，经 ssh 同时控制服务端：Synergy ↔ Deskflow 切换与回滚，不带参数看状态 |
| `config/server-Deskflow.conf` | 服务端 `~/Library/Deskflow/Deskflow.conf` 模板 |
| `config/deskflow-server.conf` | 服务端的外部屏幕布局文件（links / options） |
| `config/client-Deskflow.conf` | 客户端 `~/Library/Deskflow/Deskflow.conf` 模板 |
| `launchd/local.deskflow.plist` | 登录时在后台打开 Deskflow 的 LaunchAgent |
| `tools/tap.swift` | 只监听的按键事件诊断 |

## 用法

1. 两台都装 Deskflow 官方 release：<https://github.com/deskflow/deskflow/releases>。本仓不含 Deskflow 的任何代码。
2. 放配置（先备份旧文件）。把模板里的占位换成自己的：
   - `SERVER_NAME` / `CLIENT_NAME`：两台的电脑名（Deskflow 界面里显示的那个）；
   - `SERVER_LAN_IP`：服务端的局域网 IP；
   - `EXTERNAL_CONFIG_PATH`：服务端 `deskflow-server.conf` 的绝对路径。

   服务端放 `config/server-Deskflow.conf`（改名为 `Deskflow.conf`）和 `config/deskflow-server.conf`，客户端放 `config/client-Deskflow.conf`（改名为 `Deskflow.conf`），目录都是 `~/Library/Deskflow/`。
   - 坑：Deskflow 1.27 不认旧 `synergy.conf` 的 `section: screens`，每台电脑要写成 `Deskflow.conf` 里的 `[computer_<名字>]` 组，否则报 unknown computer name。
   - 想对调某台电脑的 Ctrl 与 Command，可以在它的 `[computer_<名字>]` 组里加 `modifierCtrl=super`、`modifierSuper=ctrl` 两行（模板里没有）。
   - `deskflow-server.conf` 里客户端在服务端左边，按自己的摆放改 `left` / `right`。`SERVER_LAN_IP` 是写死的，服务端 IP 变了要同步改。
   - 模板里剪贴板共享是关的（`clipboardSharing = false`、`enableClipboard=false`），TLS 与证书指纹校验是开的。
3. 两台给 Deskflow「辅助功能」权限（没有它，GUI 一启动就退出）；服务端另要「输入监控」。
4. 客户端第一次连上时，要确认服务端的证书指纹。可以在客户端先核对：

   ```
   openssl s_client -connect SERVER_LAN_IP:24800 </dev/null 2>/dev/null | openssl x509 -noout -fingerprint -sha256
   ```

5. 登录自启：两台都把 `launchd/local.deskflow.plist` 复制到 `~/Library/LaunchAgents/`。下一步的切换脚本要用到它，先放好。
6. 切换与回滚（在客户端跑，客户端要能免密 ssh 到服务端）：

   ```
   KVM_REMOTE=<服务端的 ssh 别名> ./kvm-switch.sh            # 看状态
   KVM_REMOTE=<服务端的 ssh 别名> ./kvm-switch.sh deskflow   # Synergy -> Deskflow
   KVM_REMOTE=<服务端的 ssh 别名> ./kvm-switch.sh synergy    # 回滚到 Synergy
   ```

   切换期间客户端没有共享键鼠，客户端上的权限弹窗要用屏幕共享或本地键盘去点。可选变量见脚本开头注释。

   脚本假定：两台的 Synergy 与 Deskflow 都装在 `/Applications/`，Synergy 3 的 LaunchAgent 是 `~/Library/LaunchAgents/com.symless.synergy3.plist`。切换前它先检查 ssh 免密、两台的 app 与对应 plist 都在，缺一样就什么都不改直接退出。

   副作用：切到 Deskflow 会对两台的 Synergy LaunchAgent 执行 `launchctl disable`（重启后也保持停用）并 `pkill` 结束 Synergy 进程；回滚时对 Deskflow 做同样的事，再 `launchctl enable` Synergy。想手动恢复 Synergy：`launchctl enable gui/$(id -u)/com.symless.synergy3`，再 `launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.symless.synergy3.plist`。Deskflow（默认标签 `local.deskflow`）和 `SYNERGY_EXTRA_JOB` 同理，把标签和 plist 文件名换掉即可。切换前的检查通过之后，后面每一步不再逐个核对，成功提示不代表进程一定起来了，用「看状态」确认。
7. 诊断：`swiftc tools/tap.swift -o tap && ./tap 10`，10 秒内按几下 Shift，看 `kc=` 是不是 0。没输出或打印 `TAP_FAIL` 时，给运行它的终端开「输入监控」权限。它运行期间能看到你敲的每个键，别在这时输入密码；用完可以把终端的「输入监控」权限收回。

## 已知限制

- 回滚（`kvm-switch.sh synergy`）没实跑过。
- 登录自启没经过重启验证。
- 第一次在服务端停 Synergy 时，脚本报过「synergy-core is still running」，之后状态显示已停。遇到时等几秒再看状态。
- 本仓的 `kvm-switch.sh` 是从作者自用版本泛化来的。泛化后实跑过的只有「看状态」、切换前的检查和参数校验；切换分支泛化前实跑过、泛化后没有，回滚分支前后都没跑过。
- Caps Lock 问题未解决（见上）。
- 只在两台 Mac、Deskflow 1.27.0、Synergy 3.4.0 上用过；Synergy 3.6.x 没测。

## 依赖

| 依赖 | 许可 | 说明 |
|---|---|---|
| [Deskflow](https://github.com/deskflow/deskflow) | GPL（见其仓库 LICENSE） | 用户自行安装官方 release，本仓只链接、不拷贝代码 |
| [Synergy](https://symless.com/synergy) | 专有 | 只在回滚时用到，只链接官网 |

## License

MIT，见 [LICENSE](LICENSE)。
