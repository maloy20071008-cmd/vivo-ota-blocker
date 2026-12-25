<p align="center">
  <img src="docs/assets/banner.png" alt="vivo OTA Blocker — Block OTA updates. Keep control." width="100%">
</p>

# vivo OTA Blocker

用于 vivo / iQOO 的系统更新屏蔽与异常状态修复模块，支持 KernelSU 和 Magisk 安装。当前模块版本为 **v1.10**（`versionCode=200`）。

## 下载安装

- 最新安装包：[Releases](https://github.com/maloy20071008-cmd/vivo-ota-blocker/releases/latest)（下载 `block_vivo_ota_v1.10.zip` 后在 KernelSU / Magisk Manager 中安装）
- 完整源码与更新记录：[GitHub 仓库](https://github.com/maloy20071008-cmd/vivo-ota-blocker)
- 模块更新检测：v1.10 起 `module.prop` 声明 `updateJson`，KernelSU / Magisk 管理器会读取仓库中的 `update.json` 判断是否有新版本并提示下载更新；更新后仍需重启生效

> **源码包不可刷入。** 只有 GitHub Releases 中的 `block_vivo_ota_v1.10.zip` 或运行 `bash build.sh` 生成的 ZIP 才是模块安装包；不要把 GitHub 自动生成的 Source code ZIP 直接交给模块管理器安装。

## 开源状态与许可证

本仓库公开的源码按 **GNU Affero General Public License v3.0** 发布（SPDX：`AGPL-3.0-only`），完整条款见 [LICENSE](LICENSE)。保留原作者酷狗贼及后续维护者鱼鱼的署名。

**Zygisk 对应源码待补：** `module/zygisk/arm64-v8a.so` 是 v1.6 原包内的预编译 ARM64 组件，包含 `E2EEBypassModule` / `zygisk_module_entry` 符号。目前未取得其对应 C/C++ 源码和单独的授权说明，不能宣称这一组件已经完整开源，也不能仅凭本仓库 LICENSE 推定该二进制的原始授权。

用户提供的 `shomykohai/penumbra` 当前为 Rust 编写的 MediaTek 刷机工具，不是已验证的该组件源码来源；本仓库没有合并 penumbra 的代码。详细哈希与核对记录见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。取得正确源码后，应一并补齐构建配置与授权说明。

## 功能

- 系统更新屏蔽：保留真实版本记录，把任意当前版本自动抬升为主版本号相同的未来最大值（例如 `16.1.19.x` / `16.1.20.1` → `16.999.999.999`，兼容带前缀的旧版 `PDxxxx_A_1.20.10` 格式），无需随新版本更新模块即可阻挡后续同主版本 OTA；同时禁用设备上发现的 vivo / iQOO / bbk 更新相关包及自动更新设置，卸载或关闭开关时按记录恢复。
- 设备支持：面向 **vivo / iQOO 全系** 的通用属性检测，覆盖 Funtouch / OriginOS 多代固件版本属性（`ro.vivo.product.version.incremental`、`ro.vivo.product.version`、`ro.vivo.system.product.version`、`ro.build.version.bbk`、`ro.vivo.build.version.incremental`、`ro.vivo.carton.version`、`ro.vivo.default.version`、`ro.vivo.dyn.*` 等）；内置机型表 `lib/vivo-models.tsv` 按公开型号与固件代号识别 500+ 机型，未命中时回退显示原始型号。
- 设备异常、数据空间通知状态检测与对应属性配置。
- 系统完整性相关属性伪装开关。
- Google 更新屏蔽：合并自 block_gpsu v1.7，禁用 GMS/GSF/Play 商店的 Play 系统更新组件、放弃已暂存的 Mainline 会话并写入 Intent Firewall 规则；支持 WebUI 开关、开机自动应用、卸载时恢复。
- KernelSU WebUI：功能开关、设备状态和作者信息；右上角支持简体中文 / English / Tiếng Việt / Русский 即时切换，并记住上次选择。
- 模块在线更新提示：通过 `module.prop` 的 `updateJson` 读取仓库 `update.json`，仅当远端 `versionCode` 更大时在 KernelSU / Magisk 管理器显示新版本、更新日志与下载入口。
- `e2ee 强开`：通过原包预编译 Zygisk 组件调整 vivo 服务的设备风险门禁；这**不等于**重新实现加密，也不保证相关服务的安全性、可用性或所有机型兼容。

## 安装与风险

1. 备份重要数据，并确保可通过 Root 管理器禁用/卸载模块。
2. 用 KernelSU 或 Magisk Manager 安装构建出的模块 ZIP；不支持 Recovery 安装。
3. 重启后检查配置和实际状态。使用原生注入功能还需兼容的 Zygisk 环境。

本项目不是 vivo 官方项目。屏蔽系统更新可能导致错过安全补丁；属性伪装与设备风险门禁调整可能影响云空间、查找、密码箱等功能。不得把“开关已启用”视为手机实测成功或安全保证。当前发布前验证为主机端模拟测试，**未完成真机兼容性验证**。

## 从源码构建

需要 Bash、Python 3；运行 WebUI 测试还需 Node.js 20 或更高版本。Windows 推荐 Git Bash，Linux 可直接使用 Bash。

```sh
bash tests/test_vivo_state.sh
bash tests/test_vivo_ota.sh
bash tests/test_webui_action.sh
bash tests/test_customize.sh
node tests/test_webui_app.mjs
node tests/test_webui_static.mjs
bash build.sh
```

输出：`block_vivo_ota_v1.10.zip`。构建采用固定文件顺序、时间戳和权限；源码文档、测试与 GitHub 配置不会进入安装包。机型表由 `scripts/generate_vivo_models.py` 从公开机型目录生成，运行时可脱离该目录单独使用。

发布新版本时先修改 `module/module.prop` 的 `version` 与 `versionCode` 并更新 `CHANGELOG.md`，再运行 `python3 scripts/update_manifest.py` 重新生成 `update.json`；`tests/test_customize.sh` 会以 `--check` 校验清单与模块版本一致，防止忘记更新导致管理器检测不到新版本。

**构建边界：** 当前脚本只打包已提供的文件，不会从源码编译 Zygisk `.so`。在对应源码补齐前，不提供该二进制的源码可重建性保证。

## 目录

```text
module/                   模块运行文件、WebUI、预编译 Zygisk 组件
scripts/deterministic_zip.py  可重复的模块 ZIP 打包器
scripts/update_manifest.py    根据 module.prop 生成 update.json
tests/                    Shell 与 WebUI 模拟测试
docs/                     架构资料、历史设计记录和合并来源
update.json               模块管理器检查更新使用的清单
CHANGELOG.md              各版本更新记录（update.json 的 changelog 链接）
.github/workflows/ci.yml   自动测试与构建
```

## 合并说明

以用户提供的 `源码包-不可刷入-vivo-ota-block-v1.6.zip` 为新版基准，核对本地 v1.2 项目后保留 v1.6 文件，避免用旧实现覆盖新版本。原包的模块运行文件保持字节不变；新增许可证、开源说明、贡献及安全说明。历史设计文档中的本机绝对路径已脱敏为 `TARGET` / `HOST_HOME`。来源清单见 [docs/merge-provenance.json](docs/merge-provenance.json)。

历史设计文档是项目资料，不是当前安装或自动执行指令；以实际代码与测试为准。

## 参与贡献

请阅读 [CONTRIBUTING.md](CONTRIBUTING.md)。当前优先事项是补齐 `E2EEBypassModule` 的正确源码、构建链及来源授权，随后补充真机兼容性记录。安全问题请参考 [SECURITY.md](SECURITY.md)。
