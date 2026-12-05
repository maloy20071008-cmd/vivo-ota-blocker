# vivo 系统更新屏蔽与异常提示修复 WebUI 设计规格

- 日期：2026-08-22
- 状态：用户已确认最终交付
- 适用：KernelSU 为完整功能平台；Magisk 保留无 WebUI 的基础安装与 system.prop 行为。

## 目标

在现有 vivo OTA 版本伪装模块中实现：

1. 安装时独立检查设备异常与系统数据空间状态；
2. 出现明确异常时提供音量键选择，默认修复；
3. 以可逆的 system.prop 覆盖处理对应提示，不触碰分区、RPMB、AVB、OEM/cust 或官方恢复流程；
4. 提供离线、竖屏优先的 KernelSU WebUI，用于查看和修改三个功能开关；
5. 在模块描述中展示当前机型、系统版本和由 ∞ / ✅ / ❌ 表示的异常提示状态；
6. 生成可安装 ZIP、架构文档和自动化验证结果。

## 已确认的安装体验

- 日志仅展示 Root 环境、机型、系统版本、两项检测结果、选择结果和完成状态。
- 正常项打印 ✓；只有一项异常时只打印该项异常。
- 出现至少一项明确异常时显示：音量+：修复[推荐]、音量-：跳过修复。
- 音量+ 选择修复；音量- 选择跳过修复。
- 无输入、无法读取按键、非预期按键和 10 秒超时均默认修复。
- 修复分支只打印“正在修复…”和“修复完成”，不展示属性名、属性值或修复细节。
- 不读取或打印酷安/GitHub 用户名、微信昵称/账号/邮箱、手机号或运营商号码。
- 不显示官方恢复、全量 OTA、刷写 cust 或恢复模式引导。

## 模块元数据

模块 ID 保持不变，避免被管理器视为新模块。归档中的静态 module.prop 必须是：

~~~properties
id=block_vivo_ota
name=vivo 系统更新屏蔽与异常修复
version=v1.2
versionCode=120
author=酷安@酷狗贼 | 刷机|ROOT 加群 1039639227
description=安装后显示当前机型与配置状态
~~~

安装完成后，实际模块描述和 KernelSU 的动态描述都使用单行格式：

~~~text
当前机型: <model> | 系统版本: <version> | OTA屏蔽: <✅|❌> | 数据空间屏蔽: <∞|✅|❌> | 设备异常屏蔽: <∞|✅|❌>
~~~

数据空间或设备异常符号必须先按当前检测结果决定，而非仅读取保存的开关值：normal（无论规则为 0 或 1）为 ∞，abnormal 且规则为 1 时为 ✅，abnormal 且规则为 0 时为 ❌，unknown（无论规则为 0 或 1）为 ❌。normal 状态不因 UI 锁定写入异常提示 prop。不得包含 OriginOS 3-7 通用、已启用、未启用或个人信息。<model> 与 <version> 必须移除换行和回车，避免写入 module.prop 时注入额外字段。

## 状态检测

两个状态独立判定为 normal、abnormal 或 unknown：

| 项目 | normal | abnormal | unknown |
|---|---|---|---|
| 设备异常 | ro.vendor.seed.customize.passed=yes；若该属性为空，则 ro.vivo.oem.name、ro.vendor.seed.customize、ro.vendor.rpmb.customize 三项均存在且相同 | passed 存在但不为 yes；若 passed 为空且三项可比值均存在但不相同 | 其余情况 |
| 系统数据空间 | ro.boot.verifiedbootstate=green 且 ro.boot.veritymode=enforcing | 两个属性均存在且任一不符合 normal 值 | 其余情况 |

passed=yes 优先于 OEM/RPMB 的比较。只有明确 abnormal 才触发安装时修复选择；unknown 显示“状态无法确认”，不伪装为通过。

## 配置与属性生成

配置键为 ota_enabled、space_enabled、device_enabled 和 device_ui_locked，取值只能是 0 或 1。

- KernelSU 使用 ksud module config 的持久配置保存四个键；脚本显式设置 KSU_MODULE=block_vivo_ota。安装器同时提供 KSU=true 和 Magisk 25.2 兼容变量时，KSU 身份必须优先。
- 未提供 ksud 的兼容路径使用模块根目录 config.prop 保存相同键。任一 KSU setter 失败时必须原子保存 file 后端偏好；后续进程不得因 list/get 恢复而用陈旧 KSU 值覆盖 file shadow。
- 安装原子保存未伪造的真实系统版本。升级时依次采用 staging 的 `real-version`、已安装模块的 `real-version`、已安装模块 `module.prop` 描述中的 `系统版本:` 字段；每一级都必须是可转换且不等于 X.Y.Z.999 的可信值。不得用模块已覆盖为 X.Y.Z.999 的 getprop 覆盖它；首次安装才从未伪造的原始 getprop 采集。
- system.prop 是每次配置变更后由脚本原子重建的输出，不允许手工追加或保留过期属性。

| 规则 | system.prop 结果 |
|---|---|
| ota_enabled=1 | 写入伪造的 ro.vivo.product.version.incremental |
| space_enabled=1 | 写入 ro.vendor.seed.notification.isEnable_2=0 |
| device_enabled=1 | 写入 ro.vendor.seed.notification.isEnable_1=0 与 ro.vendor.seed.notification.isEnable_3=0 |
| 键为 0 | 对应属性行完全不存在 |

安装默认值：OTA 始终为 1；选择修复时仅将检测为异常的提示规则设为 1；选择跳过、normal 或 unknown 不为相应异常写入属性。

当设备异常检测为 normal 时，强制 device_enabled=0 并设 device_ui_locked=1。WebUI 此时显示绿色对勾和锁定状态，但不写设备异常相关 prop。unknown 状态也不写设备异常 prop，且 WebUI 禁用该开关并显示红色八叉。设备检测为 abnormal 时，设备异常开关可编辑。

属性改动在下次重启应用；WebUI 必须明确提示“已保存，重启后生效”。

## KernelSU WebUI

正式模块结构：

~~~text
module/
├── module.prop
├── customize.sh
├── system.prop
├── webui-action.sh
├── lib/vivo_state.sh
└── webroot/
    ├── index.html
    └── assets/
        ├── app.css
        ├── app.js
        └── kernelsu.js
~~~

webroot/index.html 是 KernelSU WebUI 入口。KernelSU 自动设置 webroot 的权限与 SELinux 上下文，因此模块安装脚本不得对 webroot 递归 chmod/chcon。

### 前后端契约

webui-action.sh 是唯一 root 操作入口，只接受：

~~~text
status
set ota 0
set ota 1
set space 0
set space 1
set device 0
set device 1
~~~

其它参数必须失败。脚本不得使用 eval，不得接收 prop 名、文件路径或任意 shell 片段。WebUI 只调用硬编码动作；动作期间禁用相应按钮，成功后重新读取状态，失败后恢复界面并显示错误。

状态输出为固定键值行，避免将设备字符串拼入 shell：

~~~text
model=<sanitized model>
version=<sanitized version>
root=<KernelSU|Magisk|Unknown>
ota=<0|1>
space=<0|1>
device=<0|1>
device_status=<normal|abnormal|unknown>
device_ui_locked=<0|1>
~~~

kernelsu.js 是仅包含 exec、toast、enableEdgeToEdge、moduleInfo 的本地适配器，调用 KernelSU 的 window.ksu bridge。app.js 使用 ES module 导入该适配器；在普通浏览器中 bridge 不存在时仅显示明确的演示状态，不能假装已修改设备。

### 界面规格

- 竖屏优先，320×568、360×640、393×852 和更宽屏均可用。
- 深色、原生 CSS 的液态玻璃近似效果：高斯光晕、半透明层、backdrop-filter、高亮边框和纯色无模糊回退。它是 Web glassmorphism 近似，不声称为 Apple 原生 Liquid Glass。
- 设计读法：面向有 Root 经验的 vivo 用户的紧凑移动控制界面，深色技术质感，DESIGN_VARIANCE=3、MOTION_INTENSITY=3、VISUAL_DENSITY=6。
- 三个底部按钮：功能菜单、设备信息、关于。按钮可以切换内容，底部导航使用安全区域并不遮挡正文。
- 功能页使用三个 button[role=switch]：OTA、数据空间、设备异常。每个最小触控高度为 44px，并有 loading、disabled、error 和保存后的状态。
- 启用只显示 ✅，未启用只显示 ❌。设备正常时设备异常开关显示 ✅ 与锁定图标且不可点击，不代表 prop 已写入。
- 设备信息页显示当前机型、系统版本、Root 环境与三项符号状态。
- 关于页作者为 酷安@酷狗贼，群信息为 刷机｜ROOT 加群 1039639227，不显示“界面风格”行。
- 不使用 CDN、远程字体、远程图片或遥测；所有资源随 ZIP 离线打包。
- 可见文本不得使用 em dash。

## 安装脚本与权限

- customize.sh 只为 shell 脚本设置可执行权限，不再对整个 $MODPATH 使用递归设权。
- webroot 的权限与 SELinux 交给 KernelSU；Magisk 会保留静态文件而不提供 KSU WebUI bridge。
- lib/vivo_state.sh 是检测、配置读写、system.prop 原子重建和动态描述生成的唯一共享实现；customize.sh 与 webui-action.sh 都 source 它，防止规则漂移。
- 任何临时输出先写入同目录临时文件，成功后 mv 覆盖目标，失败时保留旧文件。
- 所有 shell、properties、HTML、CSS、JavaScript 与 META-INF 脚本必须使用 LF 换行。

## 测试与验收

自动化测试必须覆盖：

1. 新元数据、描述格式、模型/版本消毒和 ∞ / ✅ / ❌ 状态；
2. 设备与数据空间的 normal、abnormal、unknown 组合及优先级；
3. 仅一项异常、两项异常、跳过修复、音量+、音量-、超时、不可读和非预期按键；
4. 设备 normal 时 device_ui_locked=1、界面显示绿色锁定、system.prop 不含 _1/_3；
5. system.prop 每个开关组合的精确内容、去重和原子失败回退；
6. dispatcher 的白名单与恶意参数拒绝；
7. 不再存在个人信息读取/打印函数或输出；
8. WebUI 入口、固定动作、三菜单切换、无 bridge 回退、loading/disabled/error 状态、竖屏 CSS 和透明度降级；
9. 真实 KernelSU 安装器兼容变量、KSU setter 失败后的跨进程 file fallback，以及重启后升级保留真实版本；
10. bash -n、完整 shell 测试、JavaScript 语法检查、ZIP 根目录内容与 LF 检查。

真机验收：通过 KernelSU Manager 安装 ZIP，重启后检查状态切换对应的提示行为、WebUI 保存反馈和禁用逻辑。真机验收不修改分区或安全存储。

## 交付与清理

最终交付物为仓库根目录的 block_vivo_ota_v1.2.zip 与 docs/architecture.md。完成前删除本任务创建的视觉伴侣、SDD 和 worktree 临时目录；不得删除用户原有文件或最终 ZIP。

构建器只接受一个非空的 `version=` 字段，且它必须匹配 `^v?[0-9]+(\.[0-9]+)*$`。无效、重复或不安全的版本值必须在创建 ZIP 前失败；成功构建必须删除根目录旧的 `block_vivo_ota.zip`。
