# vivo 系统更新屏蔽模块架构

## Purpose

本模块在已 Root 的 vivo / iQOO 设备上管理由模块自身写入的系统更新与通知展示规则，并提供 KernelSU WebUI 操作入口。系统更新屏蔽按设备实际存在的 Funtouch / OriginOS 固件版本属性做同主版本未来最大值伪装，并额外禁用系统更新相关包与自动更新设置，覆盖版本属性缺失或不同代际属性名变化的情况。

v1.5 起新增能力，边界与 v1.4 及更早版本不同：

- **完整性伪装**（`integrity_enabled`，随包默认开启）：把 `ro.boot.verifiedbootstate`、`ro.boot.veritymode`、`ro.boot.vbmeta.device_state`、`ro.debuggable` 等风控弱信号改写成出厂值。它**确实会改写底层完整性属性的可见值**（不改变 AVB/RPMB 真值），默认开启，可在 WebUI 关闭。
- **e2ee 强开**（`e2ee_enabled`，默认开启）：写 `persist.vivo.e2ee_force=1`，由 `zygisk/arm64-v8a.so` 在该进程内把 `DeviceCreditConfig.DangrounsConfig` 置空，使云空间/查找/密码箱跳过设备风险门禁。
- **Google 更新屏蔽**（`gpsu_enabled`，默认开启）：合并自 block_gpsu v1.7；`lib/google_update.sh` 负责禁用 GMS/GSF/Play 商店更新组件与 factoryota、放弃 staged session、写入 Intent Firewall 规则；`service.sh` 开机应用，WebUI 即时切换，`uninstall.sh` 恢复组件与规则。
- **全系 vivo 更新包屏蔽**（由 `ota_enabled` 控制）：`lib/vivo_ota.sh` 动态发现 `com.vivo.*` / `com.bbk.*` / `com.iqoo.*` 等更新相关包，按用户禁用并备份自动更新设置；`service.sh` 开机应用，WebUI 切换 OTA 开关或卸载时恢复记录的原状态。`lib/vivo-models.tsv` 提供公开型号与固件代号到展示名的映射。

安装期的“修复”仍然只改变模块拥有的通知展示配置，不修改 AVB、RPMB 或 OEM 定制事实。

## Module tree

```text
module/
├── module.prop                         模块元数据（含 updateJson）和动态描述
├── system.prop                         由状态库生成的覆盖属性
├── config.prop                         文件后端配置
├── customize.sh                        Manager 安装流程
├── service.sh                          开机应用包屏蔽与 Google 更新屏蔽
├── uninstall.sh                        卸载恢复包、组件与设置
├── webui-action.sh                     WebUI 固定动作入口
├── lib/vivo_state.sh                   检测、配置、渲染与状态协议
├── lib/vivo-models.tsv                 机型/代号展示名映射表
├── lib/vivo_ota.sh                     vivo/iQOO 更新包与自动更新设置屏蔽
├── lib/google_update.sh                Google Play 系统更新屏蔽
├── lib/gpsu-components.txt             GMS/GSF/Play 商店组件清单
├── webroot/
│   ├── index.html
│   └── assets/{app.css,app.js,bg.jpg,i18n.js,kernelsu.js,state.js}
├── zygisk/arm64-v8a.so                  e2ee 注入伴生库
└── META-INF/com/google/android/
    ├── update-binary
    └── updater-script
```

`build.sh` 通过 `scripts/deterministic_zip.py` 将这些 runtime 文件以 ZIP 根目录布局写入 `block_vivo_ota_<version>.zip`（版本号取自 `module.prop`）；`RUNTIME_ROOTS` 必须包含 `zygisk`，否则 e2ee 伴生库会被静默漏打；条目顺序、时间戳、Unix mode 和存储方式固定，因此源文件 mtime 改变不会影响 SHA-256。测试、构建脚本和 `.superpowers` 不会进入安装包。安装时另行原子创建 `real-version`；KSU 写入失败后还会原子创建 `.config-backend` 后端偏好标记。运行期包屏蔽记录 `ota-applied-packages.list`、设置备份目录 `ota-settings-backup` 与 Google 更新组件记录 `gpsu-applied.list` 也都属于运行时状态，不属于发布 ZIP。

## 模块更新提示（v1.10 起）

`module/module.prop` 声明 `updateJson=https://raw.githubusercontent.com/maloy20071008-cmd/vivo-ota-blocker/main/update.json`。KernelSU / Magisk 管理器读取该 JSON 的 `version`、整数 `versionCode`、`zipUrl` 与 `changelog`，仅在远端 `versionCode` 大于已安装值时提示有更新。

`scripts/update_manifest.py` 从 `module.prop` 读取 `version` 与 `versionCode` 生成 `update.json`：`zipUrl` 指向对应 GitHub Release 的 `block_vivo_ota_<version>.zip`，`changelog` 指向 main 分支的 `CHANGELOG.md`。不带参数时重写清单，`--check` 只校验并在缺失或过期时以非零退出（`tests/test_customize.sh` 会调用）。发布顺序为：更新 `module.prop` 与 `CHANGELOG.md`、运行脚本、提交并推送 main 与版本 tag、发布 Release 并上传 ZIP；`update.json` 属仓库发布元数据，不进入安装包。旧版 v1.9 及更早模块没有 `updateJson` 字段，需要手动安装一次 v1.10，之后即可自动检测后续版本。

## Installation state machine

安装只在 KernelSU 或 Magisk Manager 的 boot mode 中继续；Recovery 的 `update-binary` 路径会被 `customize.sh` 拒绝，并且不含手工复制或递归权限分支。安装读取版本、设备状态和数据空间状态，始终启用 OTA 屏蔽；设备或空间异常时先显示“音量+：修复[推荐]、音量-：跳过修复”，再区分显式选择、无输入、不可用、非预期输入和超时反馈。正常设备锁定设备修复开关并关闭设备通知规则；异常设备按选择启用或关闭规则；未知状态关闭并锁定设备开关。修复日志只显示用户可理解的状态、选择和进度，不显示底层属性名或值。最后重建 `system.prop` 并刷新描述。包屏蔽与 Google 更新组件屏蔽在重启后由 `service.sh` 等待系统启动完成再应用，安装脚本本身不调用 `pm` / `settings`。

## Device/data detection matrix

| 目标 | 证据 | normal | abnormal | unknown |
| --- | --- | --- | --- | --- |
| 设备定制 | `ro.vendor.seed.customize.passed` 优先；否则 OEM、seed、RPMB 三值 | `passed=yes`，或三值齐全且相等 | `passed` 非 `yes`，或三值齐全但不相等 | 证据缺失 |
| 数据空间 | `ro.boot.verifiedbootstate` 与 `ro.boot.veritymode` | `green` + `enforcing` | 两值齐全但组合不同 | 任一证据缺失 |

检测结果只用于决定模块的默认通知规则和可操作性，不改写这些属性或其底层来源。

## Config backends

配置键限定为 `ota_enabled`、`space_enabled`、`device_enabled`、`device_ui_locked`、`integrity_enabled`、`e2ee_enabled` 和 `gpsu_enabled`，值只能是 `0` 或 `1`。入口脚本先统一选择一次后端：显式 `KSU=true` 先于 KernelSU 安装器兼容导出的 `MAGISK_VER_CODE=25200` 判定；仅在 KernelSU 不存在时才把 Magisk 变量当作文件后端证据。KernelSU 只有在只读的 `ksud module config list` 能力探测成功时才使用 KSU 后端，否则整次操作回退文件后端。不能用 `get` 探测，因为官方实现会对尚未创建的键返回失败。KSU 初始化时以已有 KSU 值为准同步文件 shadow，缺失键从文件默认值迁移到 KSU；后续 KSU 写入也同步文件。任一 setter 失败时，脚本先原子写入 `.config-backend` 的 `file` 偏好，再把请求值写入 file shadow；后续进程和重新 source 会在探测 KSU 前遵循该标记，不再让陈旧 KSU 值覆盖用户已保存的文件值。KernelSU 的动态描述仍写入 `override.description`，同时 `module.prop` 保持同样的可用描述。

## Atomic system.prop regeneration

每次安装或允许的 WebUI 更新后，`render_system_prop` 在模块目录创建临时文件，写入当前启用选项对应的属性后才以 `mv` 替换 `system.prop`。写入失败不会覆盖已有文件。OTA 规则先读取 `ro.vivo.product.version.incremental`，缺失或无法解析时回退到 `real-version` 及已保存真实版本；主属性写成纯数字未来最大值 `X.999.999.999`，设备上实际存在的同源固件版本属性（`ro.vivo.product.version`、`ro.vivo.system.product.version`、`ro.build.version.bbk`、`ro.vivo.build.version.incremental`、`ro.vivo.carton.version`、`ro.vivo.default.version`、`ro.vivo.dyn.*` 等）按各自原格式保留字母前缀并抬升后续版本段。转换对已经伪造的值保持幂等，并通过 `is_trusted_real_version` 拒绝旧版 `.999` 与新版伪造值被保存为真实版本；真实版本独立原子保存在 `real-version`，供描述和 WebUI 展示。首次安装只接受未伪造的原始属性值；升级 staging 依次读取 staging 的 `real-version`、已安装模块的 `real-version`、已安装模块 `module.prop` 描述中的 `系统版本:` 字段，并可回退遍历所有 vivo 固件版本属性。每一个候选值都要通过可转换且不属于旧版 `X.Y.Z.999` / 新版 `X.999.999.999` / 带前缀 `_X.999.999.999` 伪造格式的校验，因此覆盖刷写时仍可从旧模块信息或旧版 Funtouch 属性恢复真实版本。空间和设备规则仅控制对应的模块通知展示属性。

## 机型识别

`get_device_model` 读取 `ro.product.brand`（或备用品牌属性）并依次尝试 `ro.vivo.market.name`、`ro.product.marketname`、`ro.product.model`、`ro.vivo.product.release.model`、`ro.vivo.product.model`、`ro.product.model.bbk`、`ro.vivo.product.release.name`。`lib/vivo-models.tsv` 为三列 TSV（品牌、公开型号或固件代号、展示名），同一键存在品牌差异时优先匹配品牌行，否则使用 `*` 回退行；全部未命中时显示清洗后的原始属性值。表由 `scripts/generate_vivo_models.py` 从公开机型目录生成。

## vivo 更新包与设置屏蔽

`lib/vivo_ota.sh` 在 `ota_enabled=1` 时枚举已安装包：固定匹配 `com.bbk.updater`、`com.vivo.cota`、`com.vivo.updater`、`com.vivo.ota`、`com.vivo.systemupdate`、`com.vivo.updateservice`、`com.bbk.upgrade`、`com.vivo.upgrade`、`com.iqoo.updater`、`com.iqoo.ota`、`com.iqoo.update`，并匹配 `com.vivo|bbk|iqoo|android.bbk` 下含 updater/update/upgrade/ota/fota/cota/sysup 的包名，排除 appstore、safecenter、account、browser、cloud、push、configupdater。对每个包向系统用户与已发现的多用户执行禁用，已处于禁用状态的包不记录、卸载时不会误启用；成功修改的 `用户|包名` 写入 `ota-applied-packages.list`。同时把自动更新相关 `settings`（`global ota_disable_automatic_update`、`global vivo_update_auto_download`、延迟/进程更新可用标记、`system bbk_update_notice`、`system upgrade_to_os4`、`secure is_execute_upgrade`）写入目标值，并在 `ota-settings-backup` 保存原值（原本不存在则保存 `__UNSET__`，原本已等于目标值则不记录）。`vivo_ota_restore` 只恢复记录过的包和设置，随后删除记录文件与备份目录；WebUI 关闭 OTA 开关或卸载模块时调用。

## Dynamic description format

`refresh_description` 先读取设备和数据空间的当前检测结果，再读取市场名、备用市场名和产品型号（按机型表识别），并优先读取安装时保存的真实版本；所有展示值被压成单行。它只替换已有 `module.prop` 的 `description=` 行，KernelSU 后端还保存 `override.description`。格式为：`当前机型: <model> | 系统版本: <version> | OTA屏蔽: <symbol> | 数据空间屏蔽: <symbol> | 设备异常屏蔽: <symbol> | 完整性伪装: <symbol> | e2ee强开: <symbol> | Google更新屏蔽: <symbol>`；后三项只看对应开关的保存值。OTA 符号仍只由 `ota_enabled` 决定；数据空间和设备异常符号遵循下表，正常状态不受保存规则值影响：

| 检测结果 | 已保存规则 | 描述符号 |
| --- | --- | --- |
| normal | 0 或 1 | `∞` |
| abnormal | 1 | `✅` |
| abnormal | 0 | `❌` |
| unknown | 0 或 1 | `❌` |

## WebUI bridge security boundary

页面经 `kernelsu.js` 调用模块桥接，只能请求固定的 `status` 和 `set <ota|space|device|integrity|e2ee|gpsu> <0|1>` 动作。适配器遵循 KernelSU 原生三参数契约：JSON 序列化 options，为每次 exec 注册唯一的 window callback，收到 `(errno, stdout, stderr)` 后清理，并在同步异常时同样清理；初始化还会有界等待 bridge 晚注入并调用 `enableEdgeToEdge(true)`。`webui-action.sh` 验证参数数量、操作名和允许值，拒绝任意命令。设备设置还要求 UI 未锁定且检测结果为 `abnormal`；成功操作后才重新渲染属性、刷新描述并返回固定十二行状态协议（`model`、`version`、`root`、`ota`、`space`、`space_status`、`device`、`device_status`、`device_ui_locked`、`integrity`、`e2ee`、`gpsu`），其中 `space_status` 与 `device_status` 为 `normal` 时，设备页显示 `∞`。`ota` 切换会调用 `vivo_ota_apply` / `vivo_ota_restore`，`gpsu` 切换会调用 `gpsu_apply` / `gpsu_restore`。

## UI locking behavior

前端在状态加载、bridge 缺失或变更处理中禁用开关；一次变更失败会保留最后有效状态、恢复交互并允许重试。保存成功的 banner 与 toast 均提示“已保存，重启后生效”。每个合法 status/set 事务先根据实时设备检测协调配置：normal 原子清除设备修复并锁定，abnormal 解锁成为可编辑状态，unknown 清除并锁定，因此不会残留 `_1/_3` 却由 UI 掩盖。功能页包含 e2ee 强开、OTA、Google 更新屏蔽、数据空间、设备异常、完整性伪装六个开关；设备页显示机型、真实版本、Root 环境与六项 ✅/❌，unknown 使用红色 ❌。正常设备的开关显示绿色锁定开启，但不写设备通知属性。

## WebUI language switching

右上角语言切换器提供简体中文（`zh`，默认）、English（`en`）、Tiếng Việt（`vi`）和 Русский（`ru`）。`assets/i18n.js` 保存四语文案表及 `normalizeLanguage` / `translate` 工具；HTML 静态文案通过 `data-i18n` 与 `data-i18n-aria-label` 标记，动态状态、错误、toast 和 ARIA 标签由 `app.js` 重绘。启动时读取 localStorage 的 `vivo_ota.language` 并应用到 `<html lang>`、文档标题与全部界面；切换语言会立即重绘当前状态并保存选择。`state.js` 与 `kernelsu.js` 抛出的错误附带稳定错误码，便于按当前语言显示；原有中文 `message` 字段保留作为兼容后备。语言资源全部随模块包发布，不依赖网络。

## KSU versus Magisk behavior

KernelSU 在能力探测成功时提供 `ksud` 配置后端、WebUI bridge 以及 `override.description`；旧版、缺失或失败的 `ksud` 使用同步的文件 shadow。Magisk 始终使用模块文件后端和 Manager 安装流程。两种 Root 环境共享 `customize.sh`、检测规则、属性渲染和安全动作白名单；未识别环境仅在状态中显示 `Unknown`。

## Test matrix

| 范围 | 测试 |
| --- | --- |
| 检测、配置、原子写入、多属性版本恢复、机型表、官方 KSU 环境与跨进程 fallback | `tests/test_vivo_state.sh` |
| 更新包发现、多用户禁用、设置备份与恢复 | `tests/test_vivo_ota.sh` |
| 安装选择、升级真实版本、KSU/Magisk 后端、ZIP 清单、mtime 重复构建、LF 与 `update.json` 清单一致性 | `tests/test_customize.sh` |
| 动作白名单、真实版本保留、设备状态转换和属性更新 | `tests/test_webui_action.sh` |
| 静态 WebUI、原生 callback bridge 与 CSS 契约，以及四语词条/HTML 标记一致性 | `tests/test_webui_static.mjs` |
| 加载、锁定、保存、失败重试、三符号生命周期、语言切换与持久化 | `tests/test_webui_app.mjs` |
| 320×568 关于页行盒与横向溢出 | 本地浏览器 computed-style/geometry 回归 |
| 打包清单、zygisk 依赖、测试与构建 | `.github/workflows/ci.yml` |
| JavaScript/Python 语法与安装包 | Node/Python 语法检查、`build.sh`、ZIP reader |

## Operational limits

模块需要可用的 Root Manager 和可读系统属性；无法获得检测证据时会返回 `unknown` 而不是推断正常。机型表覆盖公开目录内的型号与代号，未收录或属性缺失时显示原始值，不代表设备不受支持。更新包屏蔽依赖包名匹配和 `pm` / `settings` 权限；不同系统版本若使用未匹配的更新包名或重新启用更新组件，仍由版本属性伪装继续拦截。关闭 OTA 开关或卸载会按记录恢复，但不会恢复那些在模块启用前就已被用户手动禁用的包或非目标设置。它不绕过 bootloader 状态、不修改 AVB 验证、不写入 RPMB，也不改变 OEM 定制事实。“修复”只更改模块拥有的通知展示规则。构建机需要 Python 3；安装包只包含运行所需文件，且所有已发布文本文件使用 LF 行尾。
