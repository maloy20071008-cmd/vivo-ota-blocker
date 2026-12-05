# vivo 屏蔽系统更新 KernelSU 模块 实施计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 构建一个 KernelSU 模块，通过伪装 `ro.vivo.product.version.incremental` 为 `X.Y.Z.999` 屏蔽 vivo 系统升级，并在安装时把真实系统版本和当前机型记录到 `module.prop`。

**Architecture:** 模块含 `module.prop`、`system.prop`、`customize.sh`、`META-INF`。`customize.sh` 在安装时读取真实版本（`getprop ro.vivo.product.version.incremental`）与机型（`ro.vivo.market.name` → `ro.product.marketname` → `ro.product.model`），计算伪装版本写入 `system.prop`，并把真实信息写入 `module.prop` 的 description；开机后由 KernelSU/Magisk 应用 `system.prop` 覆盖只读属性。`META-INF` 为标准 Recovery 安装入口（因 `customize.sh` 拒绝 Recovery 安装，实际安装走 KernelSU/Magisk Manager）。

**Tech Stack:** POSIX sh（mksh 兼容，Android `/system/bin/sh`）、bash（本机测试）、git。

## Global Constraints

- 所有模块文件放在工作目录下 `module/` 子目录中（zip 打包时以 `module/` 内容为 zip 根）。
- 目标平台为 KernelSU，兼容 Magisk Manager；两种管理器均通过 `customize.sh` 安装。
- 只伪装 `ro.vivo.product.version.incremental`（spec 决策：不伪装 `ro.build.version.incremental`，不禁用升级应用）。
- 版本变换规则：取版本号前三个点分段，追加 `.999`（不足 3 段则整体追加 `.999`）。例：`16.3.13.0.W10.V000L1` → `16.3.13.999`。
- 机型优先级：`ro.vivo.market.name` → `ro.product.marketname` → `ro.product.model`。
- `module.prop` 元数据：`id=block_vivo_ota`、`name=vivo 屏蔽系统更新`、`author=酷狗贼 | 刷机|ROOT 加群 1039639227`。
- 所有 shell 脚本必须 POSIX/mksh 兼容（禁止 bash 数组 `read -a`、禁止 `$(( ))` 之外的 bash 语法）。
- 每个 shell 脚本必须通过 `bash -n` 语法检查。
- 测试脚本用 bash 运行；测试通过后逐任务 git commit。

---

## 文件结构

```
HOST_HOME\Desktop\TOOL\vivo 屏蔽系统更新\
├── .gitignore
├── build.sh                         # 打包脚本（Task 4）
├── block_vivo_ota.zip               # 构建产物，git 忽略
├── docs/superpowers/
│   ├── specs/2026-08-16-vivo-ota-blocker-design.md   # 已完成
│   └── plans/2026-08-16-vivo-ota-blocker.md          # 本文件
├── module/
│   ├── module.prop                  # 元数据；description 安装时被填充
│   ├── system.prop                  # 模板；安装时被 customize.sh 覆写
│   ├── customize.sh                 # 安装脚本（纯函数 + main）
│   └── META-INF/com/google/android/
│       ├── update-binary            # Recovery 安装入口（标准模板）
│       └── updater-script           # 内容为 #MAGISK
└── tests/
    └── test_customize.sh            # 单元 + 集成测试
```

---

### Task 1: 初始化 git 仓库与模块脚手架

**Files:**
- Create: `.gitignore`
- Create: `module/module.prop`
- Create: `module/system.prop`
- Create: `module/META-INF/com/google/android/updater-script`
- Create: `module/META-INF/com/google/android/update-binary`
- Run: `git init`（在工作目录）

**Interfaces:**
- Consumes: 无
- Produces: `module/` 目录骨架；Task 2 在其上添加 `customize.sh`

- [ ] **Step 1: 创建 `.gitignore`**

```
block_vivo_ota.zip
```

- [ ] **Step 2: 创建 `module/module.prop`**

```
id=block_vivo_ota
name=vivo 屏蔽系统更新
version=v1.0
versionCode=100
author=酷狗贼 | 刷机|ROOT 加群 1039639227
description=屏蔽 vivo 系统更新
```

- [ ] **Step 3: 创建 `module/system.prop`（模板，安装时会被覆写）**

```
# 此文件在安装时由 customize.sh 根据设备真实版本号写入伪装版本
# 例如：ro.vivo.product.version.incremental=16.3.13.999
```

- [ ] **Step 4: 创建 `module/META-INF/com/google/android/updater-script`**

```
#MAGISK
```

- [ ] **Step 5: 创建 `module/META-INF/com/google/android/update-binary`**

```sh
#!/sbin/sh
umask 022

ui_print() { echo "$1"; }
abort() { ui_print "$1"; exit 1; }

# 调用方式: update-binary <version> <outfd> <zipfile>
OUTFD=$2
ZIPFILE=$3

MODID=block_vivo_ota
TMPDIR=/dev/tmp/module_install
rm -rf "$TMPDIR"
mkdir -p "$TMPDIR"

if ! unzip -oq "$ZIPFILE" -d "$TMPDIR"; then
  abort "! 无法解压模块包"
fi

# 模拟 Manager 安装环境；customize.sh 会因 BOOTMODE=false 拒绝 Recovery 安装
MODPATH=$TMPDIR
BOOTMODE=false
KSU=false
API=$(getprop ro.build.version.sdk 2>/dev/null)
[ -n "$API" ] || API=35

if [ -f "$MODPATH/customize.sh" ]; then
  # shellcheck source=customize.sh
  . "$MODPATH/customize.sh"
else
  abort "! 模块缺少 customize.sh"
fi

# customize.sh 成功返回后才走到这里（Recovery 下会被 BOOTMODE 检查拦截）
INSTALL_DIR=/data/adb/modules/$MODID
rm -rf "$INSTALL_DIR"
mkdir -p "$INSTALL_DIR"
cp -rf "$TMPDIR/." "$INSTALL_DIR/"
rm -f "$INSTALL_DIR/customize.sh"
find "$INSTALL_DIR" -type f -exec chmod 755 {} \;
chmod 644 "$INSTALL_DIR/module.prop" "$INSTALL_DIR/system.prop" 2>/dev/null
rm -rf "$TMPDIR"
ui_print "- 安装完成：$MODID"
```

- [ ] **Step 6: 初始化 git 并提交**

```bash
cd "HOST_HOME\Desktop\TOOL\vivo 屏蔽系统更新"
git init
git add .gitignore module
git commit -m "feat: scaffold block_vivo_ota module"
```

说明：若 `git config user.name` / `user.email` 未配置，先执行
`git config user.name "Claude" && git config user.email "noreply@anthropic.com"`（仅仓库级）。

- [ ] **Step 7: 验证脚手架**

```bash
bash -n module/META-INF/com/google/android/update-binary
grep -E '^(id|name|version|versionCode|author|description)=' module/module.prop | wc -l
git -C "HOST_HOME\Desktop\TOOL\vivo 屏蔽系统更新" log --oneline -1
```

Expected: `bash -n` 无输出；第二个命令输出 `6`；git log 显示 scaffold 提交。

---

### Task 2: customize.sh 纯函数（版本变换 + 机型解析）与单元测试

**Files:**
- Create: `module/customize.sh`
- Create: `tests/test_customize.sh`
- Test: `tests/test_customize.sh`

**Interfaces:**
- Consumes: Task 1 的 `module/` 目录
- Produces: `fake_version <ver>`（echo 伪装版本）、`resolve_model`（echo 机型）——Task 3 的 `main()` 使用

- [ ] **Step 1: 创建 `module/customize.sh`（本任务只含纯函数，不含安装流程）**

```sh
#!/system/bin/sh

# ---------------------------------------------------------------
# 纯函数（可被单元测试单独 source，不依赖安装环境）
# ---------------------------------------------------------------

# fake_version <ver>：取版本号前三个点分段并追加 .999
# 例：16.3.13.0.W10.V000L1 -> 16.3.13.999
fake_version() {
  local ver="$1" a b c t
  a=${ver%%.*}
  t=${ver#*.}
  if [ "$t" = "$ver" ]; then
    printf '%s.999\n' "$a"
    return
  fi
  b=${t%%.*}
  if [ "${t#*.}" = "$t" ]; then
    printf '%s.%s.999\n' "$a" "$b"
    return
  fi
  c=${t#*.}
  c=${c%%.*}
  printf '%s.%s.%s.999\n' "$a" "$b" "$c"
}

# resolve_model：按优先级获取当前机型
# ro.vivo.market.name -> ro.product.marketname -> ro.product.model
resolve_model() {
  local prop value
  for prop in ro.vivo.market.name ro.product.marketname ro.product.model; do
    value=$(getprop "$prop" 2>/dev/null)
    if [ -n "$value" ]; then
      printf '%s' "$value"
      return
    fi
  done
}
```

- [ ] **Step 2: 创建 `tests/test_customize.sh`（本任务为单元测试）**

```bash
#!/usr/bin/env bash
set -euo pipefail

MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/module"

fail=0
check() {
  local name="$1" expected="$2" actual="$3"
  if [ "$expected" = "$actual" ]; then
    printf 'PASS  %s\n' "$name"
  else
    printf 'FAIL  %s\n      expected: %s\n      actual:   %s\n' "$name" "$expected" "$actual"
    fail=1
  fi
}

# 加载纯函数（MODPATH 为空 → 不会执行安装流程）
. "$MODULE_DIR/customize.sh"

check "4 段以上版本"      "16.3.13.999" "$(fake_version '16.3.13.0.W10.V000L1')"
check "3 段版本"          "16.3.13.999" "$(fake_version '16.3.13')"
check "第三段与第二段相同" "16.2.2.999"  "$(fake_version '16.2.2')"
check "2 段版本"          "16.2.999"    "$(fake_version '16.2')"
check "1 段版本"          "16.999"      "$(fake_version '16')"

exit "$fail"
```

- [ ] **Step 3: 运行单元测试，验证通过**

```bash
bash -n module/customize.sh
bash tests/test_customize.sh
```

Expected: `bash -n` 无输出；5 行均为 `PASS`，退出码 0。

- [ ] **Step 4: 提交**

```bash
git add module/customize.sh tests/test_customize.sh
git commit -m "feat: add version transform and model resolution helpers"
```

---

### Task 3: customize.sh 安装流程（main + guard）与集成测试

**Files:**
- Modify: `module/customize.sh`
- Modify: `tests/test_customize.sh`
- Test: `tests/test_customize.sh`

**Interfaces:**
- Consumes: Task 2 的 `fake_version` / `resolve_model`
- Produces: `customize.sh` 被 KernelSU/Magisk Manager source 后，写入 `$MODPATH/system.prop`（伪装版本）并改写 `$MODPATH/module.prop` 的 description（真实版本 + 机型）

- [ ] **Step 1: 在 `module/customize.sh` 末尾追加 `main()` 与执行守卫**

在 Task 2 内容的末尾追加：

```sh
# ---------------------------------------------------------------
# 安装流程（由 KernelSU / Magisk Manager 在执行安装时 source）
# ---------------------------------------------------------------

main() {
  ui_print ""
  ui_print "******************************************"
  ui_print "  vivo 屏蔽系统更新"
  ui_print "******************************************"

  if [ "${BOOTMODE:-}" != true ]; then
    ui_print "! 请使用 KernelSU 或 Magisk Manager 安装本模块"
    abort "! Recovery 模式安装不受支持"
  fi

  local real_ver fake_ver model
  real_ver=$(getprop ro.vivo.product.version.incremental 2>/dev/null)
  if [ -z "$real_ver" ]; then
    abort "! 无法读取真实系统版本 (ro.vivo.product.version.incremental)"
  fi

  fake_ver=$(fake_version "$real_ver")
  model=$(resolve_model)
  model=${model:-未知机型}

  ui_print "  真实系统版本: $real_ver"
  ui_print "  当前机型: $model"
  ui_print "  伪装后版本: $fake_ver"
  ui_print ""

  # 写入伪装版本号（KernelSU/Magisk 开机时应用 system.prop 覆盖 ro.* 属性）
  printf 'ro.vivo.product.version.incremental=%s\n' "$fake_ver" > "$MODPATH/system.prop"

  # 把真实版本与机型记录到 module.prop 的 description，供管理器展示
  local desc
  desc="屏蔽 vivo 系统更新 | 真实系统版本: $real_ver | 当前机型: $model"
  sed -i "s/^description=.*/description=$desc/" "$MODPATH/module.prop"

  ui_print "  安装完成"
}

# 仅当被模块安装器执行（MODPATH 由 KernelSU/Magisk 设置）时运行安装流程
if [ -n "${MODPATH:-}" ]; then
  main
fi
```

- [ ] **Step 2: 在 `tests/test_customize.sh` 中追加安装环境桩与集成测试**

在 `check` 函数定义之后、`exit "$fail"` 之前追加：

```bash
# ---- 安装环境桩（模拟 KernelSU/Magisk 安装时提供的命令） ----
getprop() {
  case "$1" in
    ro.vivo.product.version.incremental) printf '%s' '16.3.13.0.W10.V000L1' ;;
    ro.vivo.market.name)                 printf '%s' 'vivo X200 Pro' ;;
    *)                                   printf '%s' '' ;;
  esac
}
ui_print() { printf '%s\n' "$1"; }
abort() { printf 'ABORT: %s\n' "$1"; exit 1; }

# 重新加载 customize.sh（单元测试阶段 MODPATH 为空只定义函数；
# 这里重新 source 一次以定义 main；集成测试通过设置 MODPATH 触发 main）
. "$MODULE_DIR/customize.sh"

# ---- 集成测试：完整安装流程 ----
TMP=$(mktemp -d)
cp "$MODULE_DIR/module.prop" "$TMP/module.prop"
cp "$MODULE_DIR/system.prop" "$TMP/system.prop"
MODPATH="$TMP" BOOTMODE=true . "$MODULE_DIR/customize.sh"

grep -q '^ro.vivo.product.version.incremental=16.3.13.999$' "$TMP/system.prop" \
  && printf 'PASS  system.prop 写入伪装版本\n' \
  || { printf 'FAIL  system.prop 未写入伪装版本\n'; fail=1; }
grep -q '真实系统版本: 16.3.13.0.W10.V000L1' "$TMP/module.prop" \
  && printf 'PASS  module.prop 记录真实版本\n' \
  || { printf 'FAIL  module.prop 未记录真实版本\n'; fail=1; }
grep -q '当前机型: vivo X200 Pro' "$TMP/module.prop" \
  && printf 'PASS  module.prop 记录当前机型\n' \
  || { printf 'FAIL  module.prop 未记录当前机型\n'; fail=1; }

rm -rf "$TMP"
```

注意：删除旧的那行 `. "$MODULE_DIR/customize.sh"`（原在 `check` 定义之后），或保留亦可——本任务中函数定义与集成测试共用桩环境，两处 source 均可。

- [ ] **Step 3: 运行完整测试，验证通过**

```bash
bash -n module/customize.sh
bash tests/test_customize.sh
```

Expected: `bash -n` 无输出；单元测试 5 行 PASS + 集成测试 3 行 PASS，退出码 0。

- [ ] **Step 4: 手动核对集成输出**

```bash
cat "$(mktemp -d)/module.prop" 2>/dev/null || true
```

Expected（或由 Step 3 的 grep 断言覆盖）：`module.prop` 的 description 变为
`屏蔽 vivo 系统更新 | 真实系统版本: 16.3.13.0.W10.V000L1 | 当前机型: vivo X200 Pro`。

- [ ] **Step 5: 提交**

```bash
git add module/customize.sh tests/test_customize.sh
git commit -m "feat: add install flow recording real version and device model"
```

---

### Task 4: 构建 zip 与最终验证

**Files:**
- Create: `build.sh`
- Test: `tests/test_customize.sh`、`build.sh`

**Interfaces:**
- Consumes: Task 1-3 的全部模块文件
- Produces: `block_vivo_ota.zip`（可直接用 KernelSU/Magisk Manager 安装）

- [ ] **Step 1: 创建 `build.sh`**

```sh
#!/usr/bin/env bash
# 将 module/ 打包为 block_vivo_ota.zip（zip 根目录下需有 module.prop）
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT/module"
rm -f "$ROOT/block_vivo_ota.zip"

if command -v zip >/dev/null 2>&1; then
  zip -r9 "$ROOT/block_vivo_ota.zip" .
else
  powershell -NoProfile -Command "
    \$src = Get-ChildItem -Force
    \$dst = '$(cygpath -w "$ROOT/block_vivo_ota.zip")'
    Compress-Archive -Path \$src.FullName -DestinationPath \$dst -Force
  "
fi
```

- [ ] **Step 2: 运行构建**

```bash
bash build.sh
```

Expected: 生成 `block_vivo_ota.zip`。若本机无 `zip` 命令，脚本自动回退到 PowerShell `Compress-Archive`。

- [ ] **Step 3: 验证 zip 结构（module.prop 必须在根目录）**

```bash
bash -n module/customize.sh module/META-INF/com/google/android/update-binary
bash tests/test_customize.sh
unzip -l block_vivo_ota.zip   # 若本机无 unzip，用 PowerShell: tar -tf block_vivo_ota.zip
```

Expected: 全部测试 PASS；zip 列表含根级 `module.prop`、`system.prop`、`customize.sh` 与
`META-INF/com/google/android/update-binary`、`updater-script`，且无 `module/` 前缀目录。

- [ ] **Step 4: 提交**

```bash
git add build.sh
git commit -m "chore: add zip build script"
```

- [ ] **Step 5: 真机验收（用户执行，本计划范围内不自动进行）**

在 KernelSU Manager 中安装 `block_vivo_ota.zip`，然后：
1. 确认 Manager 中模块信息显示"真实系统版本: 16.3.13.0.W10.V000L1"、"当前机型: <机型>"。
2. 重启后执行 `getprop ro.vivo.product.version.incremental`，应为 `16.3.13.999`。
3. 打开"系统升级"入口，确认不再检测到新版本。

---

## Self-Review

**Spec 覆盖检查：**
- 「模块需要有 module.prop 和 system.prop 和 META-INF」→ Task 1（module.prop、system.prop、META-INF/update-binary + updater-script）。
- 「读取 ro.vivo.product.version.incremental，改最后一位为 999 → 16.3.13.999」→ Task 2 `fake_version` + Task 3 写入 `system.prop`。
- 「安装时读取原始版本号并记录到 module.prop（真实系统版本 / 当前机型）」→ Task 3 `main()`（getprop 读取 → sed 改写 description）。
- 「当前机型如何获取（参考 TEESimulator-RS）」→ Task 2 `resolve_model`，优先级 `ro.vivo.market.name` → `ro.product.marketname` → `ro.product.model`（与 supervisor.cpp 一致）。
- 「author 填 酷狗贼 | 刷机|ROOT 加群 1039639227」→ Task 1 `module.prop`。
- spec「决策：仅伪装 vivo incremental、仅版本伪装、不做 service.sh/post-fs-data、不含二进制」→ 全部遵守。

**占位符扫描：** 无 TBD/TODO；所有代码步骤都给出完整可粘贴内容。

**类型/命名一致性：** `fake_version` / `resolve_model` / `main` 在 Task 2、Task 3 中签名一致；`MODPATH` / `BOOTMODE` 用法一致；模块 id `block_vivo_ota` 在 `module.prop`、`update-binary`、`build.sh` 产物名中一致。
