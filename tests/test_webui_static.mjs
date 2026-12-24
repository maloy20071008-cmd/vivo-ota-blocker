import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const read = (path) => readFileSync(new URL(path, import.meta.url), "utf8");
const html = read("../module/webroot/index.html");
const js = read("../module/webroot/assets/app.js");
const css = read("../module/webroot/assets/app.css");
const bridgeJs = read("../module/webroot/assets/kernelsu.js");
const stateJs = read("../module/webroot/assets/state.js");
const i18nJs = read("../module/webroot/assets/i18n.js");
const actionSource = js + stateJs;
const allAssets = html + actionSource + css + bridgeJs + i18nJs;
const bridgeModule = await import(`data:text/javascript;charset=utf-8,${encodeURIComponent(bridgeJs)}`);
const stateModule = await import(`data:text/javascript;charset=utf-8,${encodeURIComponent(stateJs)}`);
const i18nModule = await import(`data:text/javascript;charset=utf-8,${encodeURIComponent(i18nJs)}`);

assert.match(html, /<main[^>]+id="app"/);
assert.match(html, /class="language-switcher"/);
assert.equal((html.match(/data-language="/g) ?? []).length, 4);
for (const language of ["en", "zh", "vi", "ru"]) assert.match(html, new RegExp(`data-language="${language}"`));
assert.match(html, /aria-pressed="true"/);
assert.match(html, /data-i18n="app\.title"/);
assert.match(html, /data-i18n-aria-label="language\.groupLabel"/);
assert.match(js, /from "\.\/i18n\.js"/);
assert.match(js, /LANGUAGE_STORAGE_KEY/);
assert.match(js, /applyTranslations/);
assert.match(js, /data-i18n-aria-label/);
assert.match(js, /aria-pressed/);
assert.match(css, /\.language-switcher/);
assert.match(css, /\.language-button\.is-active/);
assert.match(html, /role="switch"/);
assert.match(html, /data-tab="functions"/);
assert.match(html, /data-tab="device"/);
assert.match(html, /data-tab="about"/);
assert.match(html, /role="tablist"/);
assert.match(html, /role="tab"/);
assert.match(html, /role="tabpanel"/);
assert.match(html, /aria-controls="functions-panel"/);
assert.match(html, /tabindex="0"/);
assert.match(html, /tabindex="-1"/);
for (const tag of html.match(/<button[^>]+role="switch"[^>]*>/g) ?? []) {
  assert.match(tag, /disabled/);
}
assert.equal((html.match(/<button[^>]+role="switch"[^>]*>/g) ?? []).length, 6);
const functionsPanel = html.slice(html.indexOf('id="functions-panel"'), html.indexOf('id="device-panel"'));
const devicePanel = html.slice(html.indexOf('id="device-panel"'), html.indexOf('id="about-panel"'));
for (const id of ["ota-switch", "gpsu-switch", "space-switch", "device-switch", "integrity-switch", "e2ee-switch"]) assert.match(functionsPanel, new RegExp(`id="${id}"`));
for (const id of ["model-value", "version-value", "root-value", "ota-status-value", "gpsu-status-value", "space-status-value", "device-status-value", "integrity-status-value", "e2ee-status-value"]) {
  assert.match(devicePanel, new RegExp(`id="${id}"`));
}
assert.doesNotMatch(functionsPanel, /id="model-value"/);
assert.match(actionSource, /set ota 0/);
assert.match(actionSource, /set gpsu 0/);
assert.match(actionSource, /set space 1/);
assert.match(actionSource, /set device 1/);
assert.match(js, /is-locked/);
assert.match(stateJs, /const ALLOWED_ACTIONS = new Set\(Object\.values\(ACTIONS\)\)/);
assert.match(actionSource, /isTrustedModuleDir/);
assert.match(js, /reduceLifecycle/);
assert.match(js, /isInteractionDisabled/);
assert.match(js, /if \(normalLocked \|\| unknownLocked\)/);
assert.match(js, /const request = \+\+state\.requestId/);
assert.match(bridgeJs, /Number\.isInteger\(result\?\.errno\)/);
assert.doesNotMatch(bridgeJs, /Number\(errno\)/);
assert.match(js, /cwd: state\.moduleDir/);
assert.match(js, /ArrowRight/);
assert.match(js, /ArrowLeft/);
assert.match(js, /event\.key === "Home"/);
assert.match(js, /event\.key === "End"/);
assert.match(js, /button\.tabIndex = active \? 0 : -1/);
const toggleSource = js.slice(js.indexOf("const handleToggle"), js.indexOf("const activateTab"));
assert.ok(toggleSource.indexOf("if (normalLocked || unknownLocked)") < toggleSource.indexOf("const action"));
assert.ok(toggleSource.indexOf("const action") < toggleSource.indexOf("await runAction(action)"));
assert.match(toggleSource, /catch \(error\) \{[\s\S]*type: "ACTION_FAILURE"/);
assert.doesNotMatch(js, /eval\(/);
assert.match(css, /100dvh/);
assert.match(css, /backdrop-filter/);
assert.match(css, /safe-area-inset-bottom/);
assert.match(css, /\.switch\.is-on\.is-locked/);
assert.match(css, /min-width: 44px/);
assert.match(css, /min-height: 44px/);
assert.match(css, /@supports not \(backdrop-filter: blur\(1px\)\)/);
assert.match(css, /min-width: 320px/);
assert.match(css, /status-value\[data-status="unknown"\]/);
assert.match(css, /\.about-list span\s*\{[^}]*flex:\s*0 0 auto;[^}]*white-space:\s*nowrap;/s);
assert.match(html, /鱼鱼（后续维护）/);
assert.match(html, /酷狗贼/);
assert.match(html, /刷机｜ROOT 加群 1039639227/);
assert.doesNotMatch(allAssets, /https?:\/\//i);
assert.doesNotMatch(html + js + css, /—/);
assert.doesNotMatch(allAssets, /每项设置只调用受限的模块操作/);
assert.doesNotMatch(allAssets, /设备完整性检查正常/);
assert.doesNotMatch(allAssets, /离线运行，所有状态都来自模块的固定安全接口/);
assert.match(js, /∞/);

// i18n catalog and DOM contract
assert.deepEqual(i18nModule.LANGUAGES, ["zh", "en", "vi", "ru"]);
assert.equal(i18nModule.DEFAULT_LANGUAGE, "zh");
assert.equal(i18nModule.normalizeLanguage("en-US"), "en");
assert.equal(i18nModule.normalizeLanguage("vi_VN"), "vi");
assert.equal(i18nModule.normalizeLanguage("ru-RU"), "ru");
assert.equal(i18nModule.normalizeLanguage("zh-Hans-CN"), "zh");
assert.equal(i18nModule.normalizeLanguage("fr-FR"), "zh");
assert.equal(i18nModule.normalizeLanguage(null), "zh");
assert.equal(i18nModule.languageTag("zh"), "zh-CN");
assert.equal(i18nModule.languageTag("en"), "en");
assert.equal(i18nModule.languageTag("vi"), "vi");
assert.equal(i18nModule.languageTag("ru"), "ru");
assert.equal(i18nModule.translate("en", "banner.saved"), "Saved. Takes effect after reboot.");
assert.equal(i18nModule.translate("vi", "banner.actionFailed", { error: "A" }), "Lưu thất bại: A");
assert.equal(i18nModule.translate("ru", "banner.actionFailed", { error: "A" }), "Ошибка сохранения: A");
assert.equal(i18nModule.translate("zh", "missing.key"), "missing.key");
const catalogs = i18nModule.MESSAGES;
const zhKeys = Object.keys(catalogs.zh).sort();
assert.deepEqual(Object.keys(catalogs.en).sort(), zhKeys);
assert.deepEqual(Object.keys(catalogs.vi).sort(), zhKeys);
assert.deepEqual(Object.keys(catalogs.ru).sort(), zhKeys);
for (const language of i18nModule.LANGUAGES) {
  for (const key of zhKeys) {
    const value = catalogs[language][key];
    assert.equal(typeof value, "string", `${language}:${key}`);
    assert.ok(value.trim().length > 0, `${language}:${key}`);
  }
}
for (const translation of Object.values(catalogs)) {
  const htmlKeys = [...html.matchAll(/data-i18n="([^"]+)"/g)].map((match) => match[1]);
  for (const key of htmlKeys) assert.ok(Object.hasOwn(translation, key), `missing HTML text key: ${key}`);
  const ariaKeys = [...html.matchAll(/data-i18n-aria-label="([^"]+)"/g)].map((match) => match[1]);
  for (const key of ariaKeys) assert.ok(Object.hasOwn(translation, key), `missing HTML aria key: ${key}`);
}
const dynamicKeys = new Set();
for (const match of (js + stateJs + bridgeJs).matchAll(/\b(?:tr|codedError)\(\s*"([^"]+)"/g)) dynamicKeys.add(match[1]);
for (const match of (js + stateJs + bridgeJs).matchAll(/error\.code\s*=\s*"([^"]+)"/g)) dynamicKeys.add(match[1]);
for (const match of (js + stateJs + bridgeJs).matchAll(/messageKey:\s*"([^"]+)"/g)) dynamicKeys.add(match[1]);
for (const key of dynamicKeys) {
  for (const language of i18nModule.LANGUAGES) {
    assert.ok(Object.hasOwn(catalogs[language], key), `missing ${language} dynamic key: ${key}`);
  }
}
assert.notEqual(catalogs.en["banner.saved"], catalogs.zh["banner.saved"]);
assert.notEqual(catalogs.vi["banner.saved"], catalogs.en["banner.saved"]);
assert.equal(catalogs.en["language.groupLabel"], "Interface language");
assert.equal(catalogs.vi["language.groupLabel"], "Ngôn ngữ giao diện");
assert.equal(catalogs.ru["language.groupLabel"], "Язык интерфейса");
assert.equal(catalogs.ru["banner.saved"], "Сохранено. Вступит в силу после перезагрузки.");
assert.equal(catalogs.zh["language.groupLabel"], "界面语言");

assert.equal(bridgeModule.normaliseResult({ stdout: "status=ok" }).errno, undefined);
assert.equal(bridgeModule.normaliseResult({ errno: "0", stdout: "status=ok" }).errno, "0");
assert.equal(bridgeModule.normaliseResult({ errno: 0, stdout: "status=ok" }).errno, 0);
assert.throws(() => bridgeModule.assertBridgeResult(bridgeModule.normaliseResult({ stdout: "status=ok" })), /无效结果/);

{
  const nativeCalls = [];
  const edgeCalls = [];
  globalThis.window = {
    ksu: {
      exec(...args) {
        nativeCalls.push(args);
        const [command, optionsJson, callbackName] = args;
        assert.equal(command, "./webui-action.sh status");
        assert.deepEqual(JSON.parse(optionsJson), { cwd: "/data/adb/modules/block_vivo_ota" });
        window[callbackName](0, "ota=1", "");
      },
      moduleInfo: () => JSON.stringify({ path: "/data/adb/modules/block_vivo_ota" }),
      enableEdgeToEdge: (enabled) => edgeCalls.push(enabled),
      toast() {},
    },
  };
  const bridge = bridgeModule.createKernelSUBridge();
  const first = await bridge.exec("./webui-action.sh status", { cwd: "/data/adb/modules/block_vivo_ota" });
  const firstCallback = nativeCalls[0][2];
  const second = await bridge.exec("./webui-action.sh status", { cwd: "/data/adb/modules/block_vivo_ota" });
  assert.deepEqual(first, { errno: 0, stdout: "ota=1", stderr: "" });
  assert.deepEqual(second, first);
  assert.equal(nativeCalls[0].length, 3);
  assert.notEqual(nativeCalls[0][2], nativeCalls[1][2]);
  assert.equal(window[firstCallback], undefined);
  bridge.enableEdgeToEdge();
  assert.deepEqual(edgeCalls, [true]);
}

{
  globalThis.window = {};
  setTimeout(() => {
    window.ksu = { exec() {}, moduleInfo: () => "{}" };
  }, 0);
  assert.ok(await bridgeModule.waitForKernelSUBridge({ timeoutMs: 50, intervalMs: 1 }));
}

const validStatus = [
  "model=vivo X200 Pro",
  "version=16.3.13.0.W10.V000L1",
  "root=KernelSU",
  "ota=1",
  "space=0",
  "space_status=normal",
  "device=1",
  "device_status=abnormal",
  "device_ui_locked=0",
  "integrity=1",
  "e2ee=0",
  "gpsu=1",
].join("\n");
const parsedStatus = stateModule.parseStatus(validStatus);
assert.equal(parsedStatus.model, "vivo X200 Pro");
assert.equal(parsedStatus.device_status, "abnormal");
assert.equal(parsedStatus.space_status, "normal");
assert.throws(() => stateModule.parseStatus("model=vivo\nversion=1"), /缺少状态字段/);
assert.throws(() => stateModule.parseStatus(validStatus.replace("ota=1", "ota=2")), /无效状态字段/);
assert.throws(() => stateModule.parseStatus(validStatus.replace("device_status=abnormal", "device_status=broken")), /无效状态字段/);
assert.throws(() => stateModule.parseStatus(validStatus.replace("space_status=normal", "space_status=broken")), /无效状态字段/);
assert.throws(() => stateModule.parseStatus(validStatus.replace("model=vivo X200 Pro", "model=")), /无效状态字段/);
assert.throws(() => stateModule.parseStatus(validStatus.replace("version=16.3.13.0.W10.V000L1", "version=")), /无效状态字段/);
assert.throws(() => stateModule.parseStatus(validStatus.replace("root=KernelSU", "root=")), /无效状态字段/);

const loadingState = { ready: false, busy: false, demo: false, moduleDir: "/data/adb/modules/block_vivo_ota", status: parsedStatus };
const bridgeMissingState = { ...loadingState, ready: true, demo: true };
const normalLockedState = { ...loadingState, ready: true, status: { ...parsedStatus, device_status: "normal", device_ui_locked: "1" } };
const abnormalReadyState = { ...loadingState, ready: true };
assert.equal(stateModule.selectMutationAction(loadingState, "ota", false), null);
assert.equal(stateModule.selectMutationAction(bridgeMissingState, "space", false), null);
assert.equal(stateModule.selectMutationAction(normalLockedState, "device", false), null);
assert.equal(stateModule.selectMutationAction(abnormalReadyState, "ota", false), stateModule.ACTIONS.otaOn);
assert.equal(stateModule.selectMutationAction(abnormalReadyState, "gpsu", false), stateModule.ACTIONS.gpsuOn);
assert.equal(stateModule.selectMutationAction(abnormalReadyState, "gpsu", true), stateModule.ACTIONS.gpsuOff);
assert.equal(stateModule.selectMutationAction(abnormalReadyState, "space", true), stateModule.ACTIONS.spaceOff);
assert.equal(stateModule.selectMutationAction(abnormalReadyState, "device", false), stateModule.ACTIONS.deviceOn);
assert.equal(stateModule.selectMutationAction(abnormalReadyState, "integrity", false), stateModule.ACTIONS.integrityOn);
assert.equal(stateModule.selectMutationAction(abnormalReadyState, "e2ee", true), stateModule.ACTIONS.e2eeOff);
assert.ok(Object.values(stateModule.ACTIONS).includes(stateModule.selectMutationAction(abnormalReadyState, "device", false)));

const lifecycle = stateModule.createLifecycle();
const loading = stateModule.reduceLifecycle(lifecycle, { type: "LOAD_START" });
assert.equal(loading.phase, "loading");
assert.equal(stateModule.isInteractionDisabled(loading), true);

const loaded = stateModule.reduceLifecycle(loading, { type: "LOAD_SUCCESS" });
assert.equal(loaded.phase, "success");
assert.equal(loaded.ready, true);
assert.equal(stateModule.isInteractionDisabled(loaded), false);
assert.match(loaded.message, /同步/);
assert.equal(loaded.messageKey, "banner.synced");
assert.throws(() => stateModule.parseStatus("model=vivo\nversion=1"), (error) => error.code === "errors.missingStatusField");

assert.throws(() => stateModule.parseStatus(validStatus.replace("space=0", "space=2")), /无效状态字段/);
const malformedLoad = stateModule.reduceLifecycle(loading, { type: "LOAD_FAILURE", error: "无效状态字段" });
assert.equal(malformedLoad.phase, "error");
assert.equal(stateModule.isInteractionDisabled(malformedLoad), true);
assert.match(malformedLoad.message, /无法读取模块状态/);

const bridgeMissing = stateModule.reduceLifecycle(loading, { type: "BRIDGE_MISSING" });
assert.equal(bridgeMissing.phase, "no-bridge");
assert.equal(bridgeMissing.demo, true);
assert.equal(stateModule.isInteractionDisabled(bridgeMissing), true);

const normalReadyState = { ...normalLockedState, ...loaded };
assert.equal(stateModule.selectMutationAction(normalReadyState, "device", false), null);

const abnormalActionState = { ...abnormalReadyState, ...loaded };
const saving = stateModule.reduceLifecycle(loaded, { type: "ACTION_START" });
assert.equal(saving.phase, "action");
assert.equal(stateModule.isInteractionDisabled(saving), true);
assert.equal(stateModule.selectMutationAction({ ...abnormalReadyState, ...saving }, "device", false), null);
assert.equal(stateModule.selectMutationAction(abnormalActionState, "device", false), stateModule.ACTIONS.deviceOn);
const saved = stateModule.reduceLifecycle(saving, { type: "ACTION_SUCCESS" });
assert.equal(saved.phase, "success");
assert.equal(stateModule.isInteractionDisabled(saved), false);
assert.equal(saved.message, "已保存，重启后生效");
assert.equal(saved.messageKey, "banner.saved");

assert.throws(() => bridgeModule.assertBridgeResult({ errno: 1, stdout: "", stderr: "拒绝" }), /拒绝/);
const failedAction = stateModule.reduceLifecycle(saving, { type: "ACTION_FAILURE", error: "拒绝" });
assert.equal(failedAction.phase, "error");
assert.equal(failedAction.ready, true);
assert.equal(stateModule.isInteractionDisabled(failedAction), false);
assert.match(failedAction.message, /保存失败/);
assert.equal(failedAction.messageKey, "banner.actionFailed");
assert.throws(() => bridgeModule.assertBridgeResult({ stdout: "" }), (error) => error.code === "errors.invalidBridgeResult");
assert.throws(() => bridgeModule.assertBridgeResult(bridgeModule.normaliseResult({ stdout: "" })), /无效结果/);

console.log("WebUI static contract passed");
