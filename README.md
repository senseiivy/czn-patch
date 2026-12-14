# 《卡厄思梦境》国服大开关补丁工具包（PC + Android）

> 把《卡厄思梦境》(Chaos Zero Nightmare / CZN) **国服**的美术资源替换为**国际服**版本的本地补丁工具。
> 支持 **PC（WeGame 版）** 与 **Android（国服 com.tencent.czn）** 双端，完全自包含、可独立运行：
> 核心引擎（WASM）已随包保存，所有补丁都从**游戏自身的原版文件**重新计算，不依赖任何外部网站。
> 游戏更新后重跑一条命令即可重新打补丁。

⚠️ **免责声明**：本工具仅做本地资源路径替换，不修改账号、数值或网络数据。打补丁**可能违反游戏用户协议**，
风险由使用者自担。请仅用于个人学习与研究，支持正版游戏。详见 [风险与须知](#九风险与须知)。

---

## 一、原理

国服特供美术被「锁」在资源清单（manifest）的 `/zhs/`（中文特供）记录里。补丁让游戏改去加载
国际服 `shadow`（热更挂载）里的资源。核心是三件套：

1. **bin 路径模板交换（path_swap）**
   bin chunk 的字符串表里有路径模板 `{name}{ext}|{loc}/{name}{ext}` 与 `{loc}/{name}{ext}|{name}{ext}`，
   把两者顺序对调（等长/近等长替换），改变资源路径解析顺序，并更新 `ssrc_trailer` 与校验。由 WASM `build()` 完成。

2. **manifest 选择性注销（selective tombstone）——核心机制**
   用 WASM `compat_filter()` 把 base manifest 中「shadow 里有对应国际服数据」的 zhs 记录注销（tombstone）。
   注销后游戏在 base 找不到 zhs → 回退到 plain 路径 → 去 shadow 取国际服美术。
   **只注销 shadow 能补上的**，shadow 没有的保留国服，避免白图。
   （这是同类站点 1.0「盲目注销全部 zhs」的改进版——盲目注销会破坏 shadow 没有的资源。）

3. **云控覆盖 `manual/manifest.json`**
   内容固定 `{"InternationalEdition": true}`，放到游戏 `manual/` 目录，绕过账号级云控对 shadow 资源的屏蔽。

**Android 额外需要 flist**：安卓 bin 打补丁后**尺寸会变**（`ssrc_pad` 调整），
`apollo_reslist.flist` 记录各文件的尺寸/MD5，必须随之更新。**flist 没有全局内容校验和**
（头部是固定字段），只有每条目的 32 字符 ASCII MD5 会变，因此可安全地原地等长替换 MD5 字段。
PC bin 等长，无需 flist。

> **关键结论**：PC 与 Android 的 base manifest 与 shadow manifest 在同版本下**逐字节相同**，
> 但 `build()` 会按各自打的 bin 更新 manifest 里不同的 pack 条目，所以两端最终 manifest 的哈希不同，各自独立。

### 两种安装形态

| 形态 | 改动文件 | 适用 |
|---|---|---|
| **完整方案** | swapped bin + tombstone manifest + flist + manual | PC（已验证生效） |
| **tombstone-only** | tombstone manifest + 修正 flist + manual（**bin 保持原版**） | Android（已验证生效） |

**tombstone-only 足以让美术变国际服**：选择性注销 manifest 是核心机制，bin 路径交换是补充。
安卓端由于 MTP 对大 bin chunk 的写入限制（见 [安卓特别注意](#八安卓特别注意)），采用 tombstone-only：
只换 manifest + flist（小文件可写），bin 留原版。此时 tombstone manifest 内部仍引用原版 bin 的 pack 哈希，
flist 的 bin MD5 也匹配原版 bin → **完整性完全一致，游戏正常运行**。

---

## 二、目录结构

```
czn-patch/
├─ README.md                本文件（公开文档）
├─ settings.example.json    配置模板（复制为 settings.json 后填写你自己的路径）
├─ .gitignore               忽略个人配置 / 游戏资产 / 生成产物
├─ repatch-all.ps1          ★ 双端一步重打入口
├─ verify-all.mjs           完整性自检（备份 / 产物哈希 / flist↔manifest 一致性）
├─ pkg/                     核心 WASM 引擎（共享，勿改）
│   ├─ czn_ssra_wasm.js
│   └─ czn_ssra_wasm_bg.wasm
├─ lib/
│   ├─ paths.mjs            平台路径/配置/哈希工具（node 用，ROOT 由 import.meta.url 推导）
│   ├─ settings.ps1         读取根 settings.json（PowerShell 用）
│   └─ mtp.ps1              MTP 读/写/删助手（PowerShell + Shell COM）
├─ shared/                  平台参数化生成脚本（node，第一参数 pc|android）
│   ├─ guard-stock.mjs      校验当前是原版（tombstoned==0）才允许重打
│   ├─ apply.mjs            build() 生成 path-swap bin + 2.0 manifest [+flist]，备份原版
│   ├─ solve2.mjs           匹配 base zhs ↔ shadow plain，输出 matched-zhs-full.json
│   ├─ solve3.mjs           选择性 tombstone（读 keep-always.json 排除）+ 同步 flist MD5
│   └─ verify-fix.mjs       校验保留角色（如九/奈音 30047）特典记录仍 ACTIVE
├─ pc/
│   ├─ config.json          binNames / stock 路径（用 ${pcGameProd} 占位）/ usesFlist=false
│   ├─ keep-always.json     永不注销的资源路径子串（个案缺图修复）
│   ├─ repatch.ps1          ★ PC 重打（完整方案）
│   ├─ install-full.ps1     仅重装当前 solve-output manifest + manual
│   └─ rollback.ps1         还原 backup 原版 + 删 manual
└─ android/
    ├─ config.json          binNames / stock 相对路径 / usesFlist=true
    ├─ keep-always.json     同上
    ├─ pull-stock.ps1       从手机拉当前原版 → stock/（更新后先跑）
    ├─ solve-tomb-only.mjs  ★ 生成 tombstone-only manifest + 修正 flist（bin 留原版）
    ├─ repatch.ps1          ★ 安卓重打（tombstone-only 流程）
    ├─ push-tomb-only.ps1   ★ 推送 tombstone-only manifest + flist（删→拷→拉回哈希校验）
    ├─ push-full.ps1        完整方案推送（swapped bins + manifest + flist；bin 写入受限，见下）
    ├─ rollback.ps1         还原 backup 原版 + 删 manual
    └─ state-check.ps1      拉回手机文件报告哈希（确认状态一致）
```

> 运行后还会生成这些**本地产物目录**（已被 `.gitignore` 忽略，含游戏资产，请勿提交）：
> `pc/backup*`、`android/backup*`、`android/stock/`、`*/patch-output/`、`*/solve-output/`、
> `android/tomb-output/`、各 `*-verify/` 拉回校验临时目录、`matched-zhs-full.json` 等。

---

## 三、环境要求

- **Windows** + **PowerShell 5.1+**（脚本用 `powershell -ExecutionPolicy Bypass -File ...` 调用，因系统默认禁止运行脚本）。
- **Node.js v18+**（跑 `.mjs` 生成脚本与 WASM）。
- **Android**：手机以 **USB 文件传输（MTP）** 模式连接 PC；无需 Root（保守方案）。
- **写权限须知**（不同机器可能不同，本工具的设计已规避）：
  - 生成脚本（node）只往**工具包目录内**写产物；请把工具包放在 node 可写的位置。
  - 写 **PC 游戏目录**用 PowerShell（`Copy-Item`/`Set-Content`）。某些机器的安全软件会拦截 node.exe 对游戏目录的写入。
  - 写 **手机**用 MTP（PowerShell + Shell COM，见 `lib/mtp.ps1`）。
  - PowerShell 5.1 的 `Set-Content` 无 `utf8NoBOM`；纯 ASCII 内容用 `-Encoding Ascii`。
  - 读含非 ASCII 的 JSON 配置务必 `-Encoding UTF8`（PS 5.1 `Get-Content -Raw` 默认按系统 ANSI 码页解码，会乱码）。

---

## 四、配置（首次使用）

1. 复制 `settings.example.json` 为 **`settings.json`**，填写你自己的机器路径：
   ```jsonc
   {
     "nodeExe": "C:/path/to/node.exe",                 // Node v18+ 可执行文件
     "pcGameProd": "D:/WeGameApps/rail_apps/czn(XXXXXXX)/bin/appdata/prod",  // PC 游戏 prod 目录
     "androidMtpDeviceMatch": "你手机 MTP 设备名的一个稳定子串",
     "androidMtpFiles": ["Internal storage", "Android", "data", "com.tencent.czn", "files"]
   }
   ```
   - `pcGameProd`：PC（WeGame）版 CZN 安装下含 `gameres/` 与 `manual/` 的 `prod` 目录（WeGame app id 形如 `czn(<app id>)`，可在 WeGame 安装目录 `rail_apps/` 下找到）。
   - `androidMtpDeviceMatch`：手机在「此电脑」里显示的装饰名的子串；留空/匹配不到时，工具会兜底选第一个含 `Android` 文件夹的便携设备。
   - `androidMtpFiles`：从设备根到游戏 `files/` 的路径段；首段是存储根名（随系统语言不同，如 `Internal storage` / `内部存储`）。
   - `settings.json` 已被 `.gitignore` 忽略（含个人路径，不会提交）。

2. 平台逻辑配置在 `pc/config.json`、`android/config.json`（一般无需改）：
   - `binNames`：要打补丁的 bin chunk 名。**只打 manifest 实际引用的 bin**（见安卓 orphan bin）。
   - `usesFlist`：PC=false，Android=true。
   - PC 的 stock 路径用 `${pcGameProd}` 占位，运行时由 `lib/paths.mjs` 从 `settings.json` 展开。
   - `keep-always.json`：永不注销的资源路径子串数组（个案缺图修复，见 [操作手册 D](#d-个别角色美术缺图--白图--特典消失)）。

---

## 五、快速开始

**游戏更新后，双端重新打补丁（一条命令）：**
```powershell
cd <工具包目录>/czn-patch
powershell -ExecutionPolicy Bypass -File repatch-all.ps1
```
前置条件：
- **PC**：WeGame 版游戏**完全退出**；若更新器已把文件还原成原版最好（脚本会校验，已是补丁态会拒绝重打）。
- **Android**：手机**解锁**、USB 选「**传输文件 (MTP)**」、游戏**完全退出**、数据线连好。

只打一端：
```powershell
powershell -ExecutionPolicy Bypass -File repatch-all.ps1 -PcOnly
powershell -ExecutionPolicy Bypass -File repatch-all.ps1 -AndroidOnly
```

**回滚到国服原版：**
```powershell
powershell -ExecutionPolicy Bypass -File pc\rollback.ps1        # PC
powershell -ExecutionPolicy Bypass -File android\rollback.ps1   # 手机（需 MTP 连接）
```

**完整性自检：**
```powershell
node verify-all.mjs        # 校验备份/产物哈希、flist↔manifest MD5 一致性
```

---

## 六、操作手册

### A. 游戏更新后重打
- **PC**：`pc\repatch.ps1` —— guard-stock（确认原版）→ 保留旧备份为 `backup-<时间戳>` → apply（备份新原版 + build）
  → solve2（匹配）→ solve3 full（选择性注销）→ verify-fix → 装 bin + manifest + manual → 哈希校验。
- **Android**：`android\repatch.ps1` —— pull-stock（拉新原版）→ 备份 → guard-stock → solve2（匹配）
  → solve-tomb-only（生成 tombstone manifest + 修正 flist）→ push-tomb-only（删→拷→拉回哈希校验，bin 留原版）。
- **版本无关断言**：apply 只校验 `path_swap>=1`、manifest 尺寸不变、记录数/zhs 数一致、`layout_ok`，
  不硬编码版本号，故新版本只要 SSRA 格式不变即可自动重打。

### B. 仅重装当前成品（不重新计算）
- PC：`pc\install-full.ps1`（重装 solve-output manifest + manual）。
- 安卓：`android\push-tomb-only.ps1`（推送已生成的 tomb-output）。

### C. 回滚
- PC：`pc\rollback.ps1`（还原 backup + 删 manual，哈希校验）。
- 安卓：`android\rollback.ps1`（MTP 还原 backup + 删 manual，需连接手机）。

### D. 个别角色美术缺图 / 白图 / 特典消失
原因：某资源的国际服数据**本地 shadow 缺失**（shadow manifest 有字符串但 chunks 无字节，离线补不了）。
处理：把该资源的 zhs 路径子串加入对应平台的 `keep-always.json`，使其**永不注销**（恢复国服），再重打。
```jsonc
// pc/keep-always.json 或 android/keep-always.json
["model/zhs/liveevent_<角色id>"]
```
然后重新生成（PC：`node shared/solve3.mjs pc full`；安卓：`node android/solve-tomb-only.mjs`）再 install / push。
- 排查日志：PC `<prod>/logs/game_*.log`，搜 `File Not Found` / `create Failed` 定位缺图资源 id。
- **注意**：`keep-always` 保留的是 **zhs 变体**记录。若某界面（如特典大厅）直接加载 **plain 路径**
  `model/liveevent_<id>.*`（无 zhs），它仍会走 shadow 的国际服数据，不受 keep-always 影响（见 [附录](#附录九30047特典大厅为何显示未和谐国际服版)）。

### E. 云控屏蔽（立绘变白 / 黑屏 / 补丁突然失效）
先确认 `manual/manifest.json` 存在且内容为 `{"InternationalEdition": true}`。
若账号被云控屏蔽 shadow，manual 覆盖通常可解；仍不行则回滚或等待。

---

## 七、WASM 接口（备查）

`pkg/czn_ssra_wasm.js` 导出（Node 用 `initSync({module: bytes})` 初始化）：
- `allowed_bins()` → 允许的 bin 名：`bin_x86_64_b00_0.ssrc`(PC)、`bin_arm64_b01_0.ssrc`、`bin_arm64l_b02_0.ssrc`、`bin_arm_b03_0.ssrc`(手机)。
- `build(manifestU8, chunk_names[], chunksU8[], flistU8|null)` → `{manifest, chunks:[{name,data,stats,new_xxh64,secondary_updates,...}], flist?}`。
  - flist 无则传 `undefined`/`null`；安卓有 flist 必须传，输出 flist 随 bin 尺寸/哈希更新。
  - 多 bin 可一次同传；**只有 manifest 里实际引用的 bin 才能 build**。
  - build 要求 flist 含**输入 manifest** 的 MD5（否则报「flist 中未找到 md5 …」）；至少 1 个 bin。
- `compat_list_zhs(manU8)` → `{total_records, zhs_count, tombstoned_count, layout_ok, records:[{i,top,path,...}], warnings}`。
- `compat_filter(manU8, keepU32)` → 注销未保留的 zhs 记录，返回新 manifest（只动 zhs arena 字符串，不动 bin pack 引用）。

生成脚本调用顺序：`guard-stock` → `apply`(build) → `solve2`(匹配) → `solve3`(compat_filter + flist 同步) → `verify-fix`。
安卓 tombstone-only：`guard-stock` → `solve2` → `solve-tomb-only`(compat_filter + flist MD5 原地替换) → `push-tomb-only`。

---

## 八、安卓特别注意

1. **orphan bin**：手机 chunks 里可能有 `bin_arm_b03_0.ssrc`（32 位 ARMv7），但**当前 manifest 并未引用它**。
   对它跑 build 会报「manifest 中未找到 pack 条目」。故安卓只打 manifest 实际引用的 `bin_arm64_b01_0`、`bin_arm64l_b02_0`。
   若未来版本 manifest 重新引用 b03_0，再把它加回 `binNames`。
2. **bin 尺寸会变**：arm64 打补丁后尺寸变化（`ssrc_pad`），所以完整方案**必须连 flist 一起换**。
3. **MTP 两大陷阱**（本工具已规避）：
   - **`FolderItem.Size` 可能恒为 0**（元数据不填充）→ 不能用 MTP 尺寸做校验。本工具改用**拉回本地算 SHA256** 校验，
     拉取完成判定用「本地文件大小 > 0 且连续多次不变」。
   - **`CopyHere` 对已存在目标静默跳过、不覆盖**（即使加 `0x14` 标志）→ 必须**先删后拷**。
4. **bin chunk 写入受限（已知限制，完整方案暂搁置）**：在本项目的测试机上，MTP 对 `Android/data/.../chunks/` 里的
   大 bin chunk **删除/覆盖被拒**（游戏完全退出、甚至手动删除也失败；小文件 manifest/flist 则删+拷正常）。
   因此安卓当前采用 **tombstone-only**（bin 留原版）。完整 bin 方案的产物与 `push-full.ps1` 已备好，
   待解决 bin 写入后可一步装齐。可尝试的途径：**重启手机**、换 MTP 实现（如 adb / 第三方 MTP 工具）、
   手动删除 bin 后再拷入、或 Root。`push-full.ps1` 设计为「bin 先做、删除被拒即中止、不碰 manifest/flist」，
   失败不会留下半写状态。
5. **flist 与 manifest 必须同步**：flist 记录的 `manifest.ssra` MD5 必须等于**最终装入的 manifest** 的 MD5。
   tombstone 之后务必更新 flist 的该 MD5 字段（`solve3.mjs` / `solve-tomb-only.mjs` 已自动处理）。
   **bin 与 flist 要一起换**：bins 是原版时若换成记录补丁 bin 哈希的 flist，会致游戏完整性校验失败。
6. **热更会还原补丁**：游戏小热更可能把补丁 manifest 还原成原版（并更新部分资源校验值），
   但版本号/bin/shadow 可能不变。失效后重新拉 stock 重打即可。

---

## 九、风险与须知

- 打补丁**可能违反游戏用户协议**，风险由使用者自担；本工具仅本地替换美术资源路径，不改账号/数值/网络数据。
- **游戏更新必然使补丁失效**（manifest/bin/flist 版本锁定 + 哈希校验，更新器会替换文件）；
  失效 = 回到能正常游玩的国服原版，**不会损坏游戏**。重打即可恢复国际服美术。
- 重打前**务必退出游戏**；PC 脚本会检测游戏进程，安卓需自行确保游戏退出。
- 每次重打自动备份原版（旧备份保留为 `backup-<时间戳>`），可随时回滚。
- 彻底脱离 PC 给手机打补丁需 Root + Termux（有风险，不推荐）；本工具采用**保守方案：PC 有线 MTP**。
- 唯一需要找外部新工具的情形：未来 SSRA **格式变化**导致本地 WASM 解析不了（脚本会报错拒绝，不写坏文件）。
- **开源注意**：`pkg/` 的 WASM 引擎与 `reference/` 的前端参考源自第三方站点 **czn.zenshu.quest**，
  其版权/许可归原作者； redistribution 前请确认并遵守其许可。仓库**不应包含任何游戏资产文件**
  （`.ssra`/`.ssrc`/`.flist` 等，已被 `.gitignore` 忽略）——它们是游戏 copyrighted 数据，需使用者自行从本机游戏获取。

---

## 致谢

- 核心 SSRA 解析/补丁引擎（WASM）与早期原理参考源自 **czn.zenshu.quest**（小开关站点）。
- 本工具包在其原理基础上实现了**选择性注销**（避免白图）、**双端统一**、**flist MD5 同步**、
  **MTP 拉回哈希校验**、**tombstone-only 安卓方案**等改进。
