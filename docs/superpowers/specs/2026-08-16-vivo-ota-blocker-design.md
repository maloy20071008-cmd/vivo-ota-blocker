# vivo 屏蔽系统更新 KernelSU 模块 — 设计文档

- 日期：2026-08-16
- 目标设备：vivo OriginOS（当前版本号形如 `16.3.13.0.W10.V000L1`）

## 目标

提供一个 KernelSU 模块，通过伪装系统增量版本号屏蔽 vivo 的系统升级（OTA）。模块包含 `module.prop`、`system.prop`、`META-INF` 与安装脚本 `customize.sh`。

## 原理

vivo 的 OTA 检查会比对设备当前增量版本 `ro.vivo.product.version.incremental` 与升级包的目标版本。将该属性伪造成形如 `16.3.13.999` 的版本后，系统升级入口会因版本不匹配（或认为已是更高版本）而拒绝/检测不到新版本，从而屏蔽升级。

**决策记录**（用户已确认）：
- 只伪装 `ro.vivo.product.version.incremental`，不额外伪装 `ro.build.version.incremental`。
- 仅版本伪装，不禁用/冻结 vivo 系统升级应用。

## 模块结构

```
vivo 屏蔽系统更新/
├── module.prop              # 模块元数据
├── system.prop              # 安装时由 customize.sh 写入伪装版本
├── customize.sh             # 安装脚本
└── META-INF/
    └── com/google/android/
        ├── update-binary    # Magisk 标准安装入口，source 调用 customize.sh
        └── updater-script   # 内容为 "#MAGISK"
```

## 版本变换算法

输入：`ro.vivo.product.version.incremental` 的值，例如 `16.3.13.0.W10.V000L1`。

算法：
1. 按 `.` 切分为分段数组。
2. 取前 3 段，追加 `.999`。
3. 若分段数不足 3，则取全部段并追加 `.999`。

示例：`16.3.13.0.W10.V000L1` → `16.3.13.999`。

伪装值写入 `system.prop`：

```
ro.vivo.product.version.incremental=16.3.13.999
```

## 安装流程（customize.sh）

安装时设备尚未重启，`getprop` 读到的是真实值。customize.sh 以 `HOST_HOME\Downloads\customize.sh` 模板为基础合并而来，保留其"问候主人"展示（微信昵称/手机号等），**仅移除真实姓名读取**（`get_wechat_realname` 函数与其显示行）。

1. 元数据完整性校验：比对 `module.prop` 的 `id`/`name`/`author`/`description` 与脚本内置的官方常量，任一项不符（含 description 已被填充过，即二次打包特征）则 `abort` 拒绝安装。
2. `REAL_VER=$(getprop ro.vivo.product.version.incremental)`。若为空则 `abort` 并提示无法读取真实版本。
3. `FAKE_VER` = 版本变换算法(`REAL_VER`)。
4. 机型解析（优先级，来自 TEESimulator-RS 项目 `supervisor.cpp` 的 `read_device_model`）：
   - `ro.vivo.market.name`
   - 否则 `ro.product.marketname`
   - 否则 `ro.product.model`
   - 全部为空则显示"未知机型"。
5. 问候展示（原模板，echo 输出）：您好/微信信息/手机号/Root 环境/署名"酷安@酷狗贼"。
6. 逐条展示读取信息（与问候同款 `－ ●...●` 样式），每条 `sleep 3`（`INSTALL_DELAY` 环境变量可覆盖，测试置 0）：
   - `－ ●机型：<MODEL> ●`
   - `－ ●版本号：<REAL_VER> ●`
   - `－ ●正在进行伪装版本来屏蔽更新 ●`
   - `－ ●不删除系统更新，系统会一直检测为最新版本 ●`
   - `－ ●方案无 BUG，不影响性能 ●`
   - `－ ●卸载模块即可修复 ●`
   - `－ ●离线模块，仅研究使用 ●`
7. 写入 `$MODPATH/system.prop`：`ro.vivo.product.version.incremental=<FAKE_VER>`。
8. 填充 `$MODPATH/module.prop` 的 `description` 字段（不含"离线模块"字样，该提示仅在安装时展示）：
   `屏蔽 vivo 系统更新 | OriginOS 3-7 通用 | 真实系统版本: <REAL_VER> | 当前机型: <MODEL>`
9. 保持精简：不包含二进制文件；元数据校验为软校验（常量随脚本分发，二次打包者连脚本一起改即可绕过），非加密级防篡改。

## module.prop 内容

```
id=block_vivo_ota
name=vivo 屏蔽系统更新
version=v1.0
versionCode=1
author=酷狗贼 | 刷机|ROOT 加群 1039639227
description=屏蔽 vivo 系统更新 | OriginOS 3-7 通用 | 真实系统版本: <REAL_VER> | 当前机型: <MODEL>
```

其中 `description` 在安装时由 customize.sh 填充真实值。

## 开机行为

KernelSU（或 Magisk）在开机时读取模块的 `system.prop` 并应用属性，覆盖只读的 `ro.*` 属性，伪装版本生效。OTA 检查在运行期进行（用户点击检查更新或定时任务），晚于开机，因此能看到伪装值。

## 卸载 / 停用行为

移除或停用模块后，`system.prop` 不再被应用，`ro.vivo.product.version.incremental` 恢复为系统原始值。无需 `uninstall.sh`。

## 边界情况与错误处理

| 情况 | 处理 |
|---|---|
| `getprop ro.vivo.product.version.incremental` 为空 | 中止安装，提示无法读取真实系统版本 |
| 版本分段数不足 3 | 整体追加 `.999` |
| 三个机型属性全部为空 | 当前机型显示为空，ui_print 提示 |
| 在 Magisk Manager 中安装 | 兼容，`customize.sh` 的机制在 Magisk/KernelSU 相同 |

## 兼容性

- KernelSU（目标平台）
- Magisk（同一模块格式，兼容安装）
- Android SDK：不做强限制；`$API` 仅用于展示（可选）。

## 明确不做的事（YAGNI）

- 不伪装 `ro.build.version.incremental` 等其它属性。
- 不禁用/冻结系统升级应用。
- 不包含开机脚本 `service.sh` / `post-fs-data.sh`（system.prop 已足够）。
- 不包含二进制文件、sepolicy.rule、WebUI。
