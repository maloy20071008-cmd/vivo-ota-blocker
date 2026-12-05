# vivo KSU WebUI and Repair Controls Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development. Steps use checkbox syntax.

**Goal:** Deliver a flashable vivo module that blocks OTA updates, conditionally applies notification suppression, and provides a safe portrait-first KernelSU WebUI.

**Architecture:** A shared POSIX shell library owns device-state detection, persistent configuration, atomic system.prop regeneration, and dynamic module descriptions. The installer and a strict WebUI dispatcher both source that library. A static offline WebUI calls the KernelSU root bridge only through fixed dispatcher commands and presents an explicit demonstration state if the bridge is missing.

**Tech Stack:** Android BusyBox ash compatible POSIX shell, Bash test harness, static HTML/CSS/ES modules, KernelSU WebUI bridge, Node.js checks, git.

## Global Constraints

- Keep id=block_vivo_ota.
- Static metadata is name=vivo 系统更新屏蔽与异常修复, version=v1.2, versionCode=120, author=酷安@酷狗贼 | 刷机|ROOT 加群 1039639227.
- Dynamic descriptions use only ✅ and ❌ for configuration, contain model and version, and never contain OriginOS 3-7 通用, 已启用, 未启用, or personal information.
- Never read or print account, message, email, phone, or carrier data.
- The root dispatcher accepts only status and set ota|space|device 0|1.
- When device state is normal, lock the device UI on without writing device notification props.
- Do not recursively alter permissions or SELinux context under webroot.
- All shipped text files use LF line endings.
- Final ZIP contains every module runtime file at its root and excludes .superpowers and test artifacts.

---

### Task 1: Shared state engine and pure tests

**Files:**
- Create: module/lib/vivo_state.sh
- Create: tests/test_vivo_state.sh

**Interfaces:**
- Produces sanitize_single_line, detect_device_status, detect_space_status, config_get, config_set, render_system_prop, refresh_description, and emit_status.
- Consumes MODDIR, VIVO_MODULE_ID=block_vivo_ota, getprop, and VIVO_CONFIG_BACKEND=file|ksu.
- Returns normal, abnormal, unknown; all stored configuration values are 0 or 1.

- [ ] **Step 1: Write the failing pure-state tests**

Create tests/test_vivo_state.sh with a temporary module directory and a getprop stub. Include literal assertions:

~~~bash
check "passed=yes wins OEM mismatch" normal "$(detect_device_status)"
check "matched OEM values are normal" normal "$(detect_device_status)"
check "mismatched OEM values are abnormal" abnormal "$(detect_device_status)"
check "missing OEM evidence is unknown" unknown "$(detect_device_status)"
check "green enforcing is normal" normal "$(detect_space_status)"
check "orange enforcing is abnormal" abnormal "$(detect_space_status)"
check "single boot state is unknown" unknown "$(detect_space_status)"
check "newline is removed from model" "vivo X200 Pro" "$(sanitize_single_line $'vivo X200\nPro')"
~~~

Use PD2057C_CN for OEM fixture values, green/enforcing for a normal boot fixture, and orange/enforcing for an abnormal boot fixture.

- [ ] **Step 2: Run the test and verify RED**

Run:

~~~bash
bash tests/test_vivo_state.sh
~~~

Expected: failure because module/lib/vivo_state.sh does not exist.

- [ ] **Step 3: Implement minimal detection and sanitization**

Create module/lib/vivo_state.sh with:

~~~sh
VIVO_MODULE_ID=block_vivo_ota

sanitize_single_line() {
  printf '%s' "$1" | tr '\r\n' '  ' | tr -s ' ' | sed 's/^ *//;s/ *$//'
}

detect_device_status() {
  passed=$(getprop ro.vendor.seed.customize.passed 2>/dev/null)
  if [ -n "$passed" ]; then
    [ "$passed" = yes ] && { printf normal; return; }
    printf abnormal
    return
  fi
  oem=$(getprop ro.vivo.oem.name 2>/dev/null)
  seed=$(getprop ro.vendor.seed.customize 2>/dev/null)
  rpmb=$(getprop ro.vendor.rpmb.customize 2>/dev/null)
  if [ -n "$oem" ] && [ -n "$seed" ] && [ -n "$rpmb" ]; then
    [ "$oem" = "$seed" ] && [ "$seed" = "$rpmb" ] && { printf normal; return; }
    printf abnormal
    return
  fi
  printf unknown
}
~~~

Implement detect_space_status so it returns normal only for green plus enforcing, abnormal only when both properties exist and either differs, and unknown otherwise.

- [ ] **Step 4: Add failing render and atomic-write tests**

Extend tests/test_vivo_state.sh to configure ota_enabled=1, space_enabled=1, device_enabled=1 and assert exact generated system.prop:

~~~text
ro.vivo.product.version.incremental=16.3.13.999
ro.vendor.seed.notification.isEnable_2=0
ro.vendor.seed.notification.isEnable_1=0
ro.vendor.seed.notification.isEnable_3=0
~~~

Then set all values to 0 and assert an empty system.prop. Create a sentinel system.prop, force the temporary target to fail, and assert the sentinel stays unchanged.

- [ ] **Step 5: Implement configuration, rendering, and description**

Implement configuration validation:

~~~sh
case "$key" in
  ota_enabled|space_enabled|device_enabled|device_ui_locked) ;;
  *) return 1 ;;
esac
case "$value" in 0|1) ;; *) return 1 ;; esac
~~~

In KSU mode execute KSU_MODULE=$VIVO_MODULE_ID ksud module config get/set. In file mode read/write MODDIR/config.prop through MODDIR/.config.prop.tmp.$$ followed by mv. Render system.prop into MODDIR/.system.prop.tmp.$$ and move it only after every write succeeds. Refresh only the description line of MODDIR/module.prop and set KSU override.description in KSU mode.

- [ ] **Step 6: Verify GREEN**

Run:

~~~bash
bash -n module/lib/vivo_state.sh
bash tests/test_vivo_state.sh
~~~

Expected: all state, rendering, sanitization, and atomic-write assertions pass.

- [ ] **Step 7: Commit**

~~~bash
git add module/lib/vivo_state.sh tests/test_vivo_state.sh
git commit -m "feat: add shared vivo state engine"
~~~

### Task 2: Installer metadata, detection, volume choice, and privacy removal

**Files:**
- Modify: module/customize.sh
- Modify: module/module.prop
- Create: module/config.prop
- Modify: tests/test_customize.sh

**Interfaces:**
- Consumes Task 1.
- Produces an installation flow that initializes settings, applies repair choices, regenerates system.prop, and writes dynamic metadata.

- [ ] **Step 1: Write failing installer integration tests**

Replace old privacy tests with:

~~~bash
assert_not_contains "$MODULE_DIR/customize.sh" "get_wechat_"
assert_not_contains "$MODULE_DIR/customize.sh" "get_coolapk_"
assert_not_contains "$MODULE_DIR/customize.sh" "get_github_user"
assert_not_contains "$MODULE_DIR/customize.sh" "get_vivo_phone"
assert_not_contains "$MODULE_DIR/customize.sh" "get_oplus_phone"
~~~

Add fixtures for normal/normal, abnormal/normal, normal/abnormal, abnormal/abnormal, unknown/unknown. Mock getevent so KEY_VOLUMEUP repairs, KEY_VOLUMEDOWN skips, and empty, missing, or unrelated output repairs.

- [ ] **Step 2: Run RED**

~~~bash
bash tests/test_customize.sh
~~~

Expected: failures for old metadata, privacy helpers, and absent detection/choice behavior.

- [ ] **Step 3: Replace metadata and remove personal-data code**

Set module/module.prop to the static metadata in Global Constraints. Create module/config.prop:

~~~properties
ota_enabled=1
space_enabled=0
device_enabled=0
device_ui_locked=0
~~~

At the start of main() in customize.sh, source the shared library with . "$MODPATH/lib/vivo_state.sh". Remove all Coolapk, GitHub, WeChat, phone, and carrier helpers, and output only Root environment, model, version, checks, choice, and completion.

- [ ] **Step 4: Implement read_repair_choice**

Use /system/bin/getevent -qlc 1 in a background child when it is executable. Poll its output for ten one-second iterations. Return repair for KEY_VOLUMEUP, no output, missing command, malformed output, and every non-volume event. Return skip only for KEY_VOLUMEDOWN. Kill and wait for the child before returning.

- [ ] **Step 5: Implement the exact decision matrix**

~~~text
normal device: device_enabled=0, device_ui_locked=1
unknown device: device_enabled=0, device_ui_locked=0
abnormal device + repair: device_enabled=1, device_ui_locked=0
abnormal device + skip: device_enabled=0, device_ui_locked=0
normal or unknown space: space_enabled=0
abnormal space + repair: space_enabled=1
abnormal space + skip: space_enabled=0
all installations: ota_enabled=1
~~~

Prompt only when one or both states are abnormal. Call render_system_prop and refresh_description after finalizing all settings. Do not use runtime setprop.

- [ ] **Step 6: Replace recursive permissions**

Remove set_perm_recursive on MODPATH. When set_perm exists, set only MODPATH/webui-action.sh and MODPATH/lib/vivo_state.sh executable. Never change MODPATH/webroot.

- [ ] **Step 7: Verify GREEN and commit**

Run:

~~~bash
bash -n module/customize.sh module/lib/vivo_state.sh
bash tests/test_vivo_state.sh
bash tests/test_customize.sh
git add module/customize.sh module/module.prop module/config.prop tests/test_customize.sh
git commit -m "feat: add repair-aware vivo installation flow"
~~~

Expected: every fixture passes; normal device has no isEnable_1 or isEnable_3 line and has a locked UI state.

### Task 3: Strict WebUI root dispatcher

**Files:**
- Create: module/webui-action.sh
- Create: tests/test_webui_action.sh

**Interfaces:**
- Consumes Task 1.
- Produces fixed status lines and accepts only six set commands plus status.

- [ ] **Step 1: Write failing dispatcher tests**

Create tests/test_webui_action.sh with a copied temporary module and VIVO_CONFIG_BACKEND=file. Assert:

~~~bash
run_action status
assert_line "ota=1" "$output"
run_action set ota 0
assert_line "ota=0" "$output"
run_action set space 1
assert_file_contains "$TMP/system.prop" "ro.vendor.seed.notification.isEnable_2=0"
run_action set device 1
assert_file_contains "$TMP/system.prop" "ro.vendor.seed.notification.isEnable_1=0"
run_action set rogue 1
assert_nonzero
run_action set ota 2
assert_nonzero
run_action "status; touch $TMP/pwned"
assert_nonzero
assert_not_exists "$TMP/pwned"
~~~

- [ ] **Step 2: Run RED**

~~~bash
bash tests/test_webui_action.sh
~~~

Expected: failure because module/webui-action.sh does not exist.

- [ ] **Step 3: Implement the fixed dispatcher**

Source lib/vivo_state.sh. Use a case dispatcher accepting status plus set ota|space|device 0|1 only. On status, emit exactly model, version, root, ota, space, device, device_status, device_ui_locked lines. Reject device set when locked or unknown. After every valid set, regenerate system.prop and description.

- [ ] **Step 4: Verify GREEN and commit**

Run:

~~~bash
bash -n module/webui-action.sh module/lib/vivo_state.sh
bash tests/test_webui_action.sh
bash tests/test_vivo_state.sh
bash tests/test_customize.sh
git add module/webui-action.sh tests/test_webui_action.sh
git commit -m "feat: add safe webui action dispatcher"
~~~

Expected: whitelist tests pass and no arbitrary argument creates a file.

### Task 4: Offline portrait-first KernelSU WebUI

**Files:**
- Create: module/webroot/index.html
- Create: module/webroot/assets/kernelsu.js
- Create: module/webroot/assets/app.js
- Create: module/webroot/assets/app.css
- Create: tests/test_webui_static.mjs

**Interfaces:**
- Consumes Task 3 status lines and fixed commands.
- Produces a three-tab mobile WebUI that uses no arbitrary root command.

- [ ] **Step 1: Write failing static WebUI tests**

Create tests/test_webui_static.mjs with node:fs and node:assert/strict. Assert:

~~~js
assert.match(html, /<main[^>]+id="app"/);
assert.match(html, /role="switch"/);
assert.match(html, /data-tab="functions"/);
assert.match(html, /data-tab="device"/);
assert.match(html, /data-tab="about"/);
assert.match(js, /set ota 0/);
assert.match(js, /set space 1/);
assert.match(js, /set device 1/);
assert.doesNotMatch(js, /eval\(/);
assert.match(css, /100dvh/);
assert.match(css, /backdrop-filter/);
assert.match(css, /safe-area-inset-bottom/);
assert.doesNotMatch(html + js + css, /—/);
~~~

- [ ] **Step 2: Run RED**

~~~bash
node tests/test_webui_static.mjs
~~~

Expected: failure because webroot/index.html does not exist.

- [ ] **Step 3: Implement bridge and page shell**

Create a local adapter around window.ksu.exec, window.ksu.toast, window.ksu.enableEdgeToEdge, and window.ksu.moduleInfo. Its exec returns a Promise resolving to errno, stdout, stderr. index.html loads /internal/insets.css, assets/app.css, and assets/app.js as a module, with three bottom-tab sections.

- [ ] **Step 4: Implement fixed frontend actions**

Use only this frozen mapping:

~~~js
const ACTIONS = Object.freeze({
  status: "./webui-action.sh status",
  otaOn: "./webui-action.sh set ota 1",
  otaOff: "./webui-action.sh set ota 0",
  spaceOn: "./webui-action.sh set space 1",
  spaceOff: "./webui-action.sh set space 0",
  deviceOn: "./webui-action.sh set device 1",
  deviceOff: "./webui-action.sh set device 0",
});
~~~

Obtain trusted moduleDir from JSON.parse(moduleInfo()). Call exec only with ACTIONS values and cwd: moduleDir. Parse fixed key=value lines. Use textContent for device values. Provide loading, action-in-progress, success, error, and explicit no-bridge demonstration states.

- [ ] **Step 5: Implement visual requirements**

Use dark navy, one ice-blue accent, semantic green/red status only, glass panels with a solid fallback, 44px controls, and safe-area-aware bottom navigation. Device normal shows a checked locked device switch without sending a device command. About shows 酷安@酷狗贼 and 刷机｜ROOT 加群 1039639227, with no interface-style row.

- [ ] **Step 6: Verify GREEN and commit**

Run:

~~~bash
node --input-type=module --check < module/webroot/assets/app.js
node --input-type=module --check < module/webroot/assets/kernelsu.js
node tests/test_webui_static.mjs
git add module/webroot tests/test_webui_static.mjs
git commit -m "feat: add portrait kernelsu webui"
~~~

Expected: syntax and static contract checks pass.

### Task 5: Packaging, LF normalization, architecture, and final artifact tests

**Files:**
- Modify: build.sh
- Modify: .gitattributes
- Create: docs/architecture.md
- Modify: module/META-INF/com/google/android/update-binary
- Modify: module/META-INF/com/google/android/updater-script
- Modify: tests/test_customize.sh only for ZIP assertions

**Interfaces:**
- Consumes all previous module files.
- Produces a deterministic root-level block_vivo_ota.zip.

- [ ] **Step 1: Write failing packaging tests**

Add assertions that the ZIP includes exactly these runtime entries:

~~~text
module.prop
system.prop
config.prop
customize.sh
webui-action.sh
lib/vivo_state.sh
webroot/index.html
webroot/assets/app.css
webroot/assets/app.js
webroot/assets/kernelsu.js
META-INF/com/google/android/update-binary
META-INF/com/google/android/updater-script
~~~

Assert no .superpowers, tests, or module/ prefix. Add a PowerShell check rejecting CRLF in every shipped text file.

- [ ] **Step 2: Run RED**

~~~bash
bash tests/test_customize.sh
~~~

Expected: failure because build.sh omits new runtime directories and shipped line endings are not normalized.

- [ ] **Step 3: Implement deterministic package and LF rules**

Set the build list to:

~~~sh
FILES="module.prop system.prop config.prop customize.sh webui-action.sh lib webroot META-INF"
~~~

Every build branch packages only that list. Extend .gitattributes for LF on html, css, js, mjs, and META-INF paths. Normalize META-INF scripts to LF.

- [ ] **Step 4: Create docs/architecture.md**

Include these exact sections: Purpose; Module tree; Installation state machine; Device/data detection matrix; Config backends; Atomic system.prop regeneration; Dynamic description format; WebUI bridge security boundary; UI locking behavior; KSU versus Magisk behavior; Test matrix; Operational limits. Explain that 修复 changes module-owned notification presentation rules, not AVB/RPMB/OEM integrity truth.

- [ ] **Step 5: Run complete verification and build**

~~~bash
bash -n module/customize.sh module/webui-action.sh module/lib/vivo_state.sh module/META-INF/com/google/android/update-binary
bash tests/test_vivo_state.sh
bash tests/test_customize.sh
bash tests/test_webui_action.sh
node --input-type=module --check < module/webroot/assets/app.js
node --input-type=module --check < module/webroot/assets/kernelsu.js
node tests/test_webui_static.mjs
bash build.sh
tar -tf block_vivo_ota.zip
git diff --check
~~~

Expected: all commands exit 0 and the ZIP listing matches Step 1.

- [ ] **Step 6: Commit**

~~~bash
git add build.sh .gitattributes module/META-INF docs/architecture.md tests
git commit -m "docs: package vivo module webui architecture"
~~~

## Self-Review

- Task 1 owns detection precedence, sanitization, configuration, atomic output, and dynamic description behavior.
- Task 2 owns only installation interaction and calls the shared state engine.
- Task 3 owns the fixed root action surface and rejects arbitrary input.
- Task 4 owns display, tabs, feedback, and constant bridge calls.
- Task 5 owns package completeness, LF enforcement, architecture documentation, and full verification.
- Every runtime file is included in Task 5 package tests.
- No unresolved placeholder tokens remain.

## Execution Decision

The user requested continuous execution through the final ZIP. Execute this plan in this session with Subagent-Driven Development, including task-scoped reviews and a final whole-branch review.
