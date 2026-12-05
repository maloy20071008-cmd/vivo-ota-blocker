# 第三方与原始组件说明

## 作者与原始素材

模块原作者：酷狗贼。v1.6 后续维护者：鱼鱼。原模块作者字段及 WebUI 署名均保留，不把本次整理者写成原组件作者。

## Zygisk 预编译组件：源码待补

- 路径：`module/zygisk/arm64-v8a.so`
- 原包 SHA-256：`4c96d63e250fdc4f87286c5e9f8536accf07a292c2a61dbbcfe700ac32b2592f`
- ELF 架构：AArch64；导出入口：`zygisk_module_entry`。
- 可见实现名：`E2EEBypassModule`；涉及 `com.vivo.e2ee.base.devicesafe.devicecredit.DeviceCreditConfig`、`DangrounsConfig` 和 `persist.vivo.e2ee_force`。
- 对应源码与原始授权：**待补**。二进制保留自用户提供的源码包，本次没有修改或伪造其来源。公开源码许可证不替代此组件尚未确认的原始授权。

## penumbra 链接核对

用户提供：<https://github.com/shomykohai/penumbra>。核对提交：`ba90a8c6d1524c8cfbfbc7a20cb5d31fe78c4b0d`。该提交的项目是 Rust / MediaTek 刷机工具；未找到 `E2EEBypassModule` 或本组件对应的 Zygisk 源码。因此没有把它作为本组件上游，也没有复制该项目的功能代码。其 LICENSE 含标准 GNU AGPL v3 条款；本仓库采用该标准许可文本，并按用户选择将已公开源码标为 AGPL-3.0。

## WebUI 背景素材

`module/webroot/assets/bg.jpg` 原样来自用户提供的 v1.6 包；本次未替换，也未声称由 penumbra 或整理者创作。若存在独立素材授权，维护者应补充来源与适用条款。
