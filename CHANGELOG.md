# 更新记录

## v1.10

- `module.prop` 新增 `updateJson`，KernelSU / Magisk 管理器可直接检测 GitHub Releases 新版本并提示一键更新
- 新增 `update.json` 清单与 `scripts/update_manifest.py` 生成脚本，清单字段为 `version`、`versionCode`、`zipUrl`、`changelog`
- 其余模块功能与 v1.9 相同

## v1.9

- KernelSU WebUI 右上角新增四语即时切换：简体中文 / English / Tiếng Việt / Русский，并记住上次选择
- 界面状态、错误提示、toast 与无障碍标签均随语言切换，全部文案离线内置

## v1.8

- 全系 vivo / iQOO 更新屏蔽、机型库、Google 更新屏蔽、e2ee 强开、完整性伪装、数据空间与设备异常修复
- KernelSU / Magisk 安装与 KernelSU WebUI
