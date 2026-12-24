import assert from "node:assert/strict";

const moduleDir = "/data/adb/modules/block_vivo_ota";
const validStatus = ({ device = "0", deviceStatus = "abnormal", spaceStatus = "abnormal", locked = "0" } = {}) => [
  "model=vivo X200 Pro",
  "version=16.3.13.0.W10.V000L1",
  "root=KernelSU",
  "ota=1",
  "space=0",
  `space_status=${spaceStatus}`,
  `device=${device}`,
  `device_status=${deviceStatus}`,
  `device_ui_locked=${locked}`,
  "integrity=1",
  "e2ee=1",
  "gpsu=1",
].join("\n");

class FakeClassList {
  #values = new Set();

  toggle(name, force) {
    if (force) this.#values.add(name);
    else this.#values.delete(name);
  }

  contains(name) {
    return this.#values.has(name);
  }
}

class FakeElement {
  constructor(id, dataset = {}) {
    this.id = id;
    this.dataset = { ...dataset };
    this.attributes = new Map();
    this.classList = new FakeClassList();
    this.disabled = false;
    this.hidden = false;
    this.textContent = "";
    this.tabIndex = 0;
    this.listeners = new Map();
  }

  setAttribute(name, value) {
    this.attributes.set(name, String(value));
  }

  getAttribute(name) {
    return this.attributes.get(name) ?? null;
  }

  addEventListener(type, listener) {
    this.listeners.set(type, listener);
  }

  click() {
    return this.listeners.get("click")?.({ currentTarget: this });
  }

  focus() {}
}

const deferred = () => {
  let resolve;
  const promise = new Promise((next) => { resolve = next; });
  return { promise, resolve };
};

const ticks = async (count = 12) => {
  for (let index = 0; index < count; index += 1) await Promise.resolve();
};

const createStorage = (initial = {}) => {
  const values = new Map(Object.entries(initial));
  return {
    getItem(key) {
      return values.has(key) ? values.get(key) : null;
    },
    setItem(key, value) {
      values.set(key, String(value));
    },
  };
};

const createHarness = (bridge, storedLanguage = null) => {
  const elements = new Map();
  const add = (id, dataset) => {
    const element = new FakeElement(id, dataset);
    elements.set(`#${id}`, element);
    return element;
  };

  const app = add("app");
  const banner = add("state-banner");
  add("bridge-indicator");
  const switches = {
    ota: add("ota-switch"),
    gpsu: add("gpsu-switch"),
    space: add("space-switch"),
    device: add("device-switch"),
    integrity: add("integrity-switch"),
    e2ee: add("e2ee-switch"),
  };
  add("model-value");
  add("version-value");
  add("root-value");
  add("ota-status-value");
  add("gpsu-status-value");
  add("space-status-value");
  add("device-status-value");
  add("integrity-status-value");
  add("e2ee-status-value");
  add("device-description");
  add("device-switch-note");
  const tabs = [add("functions-tab", { tab: "functions" }), add("device-tab", { tab: "device" }), add("about-tab", { tab: "about" })];
  const languageButtons = [
    add("language-en", { language: "en" }),
    add("language-zh", { language: "zh" }),
    add("language-vi", { language: "vi" }),
    add("language-ru", { language: "ru" }),
  ];
  const navLabelNode = add("functions-tab-label", { i18n: "nav.functions" });
  const languageSwitcher = add("language-switcher", { i18nAriaLabel: "language.groupLabel" });
  const documentElement = { lang: "zh-CN" };
  const storage = createStorage(storedLanguage ? { "vivo_ota.language": storedLanguage } : {});
  Object.defineProperty(globalThis, "localStorage", { value: storage, configurable: true, writable: true });

  const document = {
    documentElement,
    title: "设备控制台",
    querySelector(selector) {
      return elements.get(selector) ?? null;
    },
    querySelectorAll(selector) {
      if (selector === "[role=tab]") return tabs;
      if (selector === "[data-language]") return languageButtons;
      if (selector === "[data-i18n]") return [navLabelNode];
      if (selector === "[data-i18n-aria-label]") return [languageSwitcher];
      if (selector === "[data-panel]") return [];
      return [];
    },
  };
  globalThis.document = document;
  const nativeBridge = bridge && {
    moduleInfo: bridge.moduleInfo,
    exec(command, optionsJson, callbackName) {
      const options = JSON.parse(optionsJson);
      Promise.resolve(bridge.exec(command, options)).then(
        ({ errno, stdout = "", stderr = "" }) => globalThis.window[callbackName](errno, stdout, stderr),
      );
    },
    enableEdgeToEdge: bridge.enableEdgeToEdge,
    toast: bridge.toast,
  };
  globalThis.window = { ksu: nativeBridge };
  return { app, banner, switches, elements, languageButtons, navLabelNode, languageSwitcher, documentElement, document, storage };
};

let importId = 0;
const loadApp = async (bridge, storedLanguage = null) => {
  const harness = createHarness(bridge, storedLanguage);
  const appUrl = new URL("../module/webroot/assets/app.js", import.meta.url);
  appUrl.searchParams.set("test", String(importId += 1));
  await import(appUrl.href);
  await ticks();
  return harness;
};

const assertAllDisabled = (switches) => {
  for (const control of Object.values(switches)) assert.equal(control.disabled, true);
};

{
  const status = deferred();
  const calls = [];
  const edgeCalls = [];
  const harness = await loadApp({
    moduleInfo: () => JSON.stringify({ path: moduleDir }),
    exec(command, options) {
      calls.push({ command, options });
      return status.promise;
    },
    enableEdgeToEdge(enabled) { edgeCalls.push(enabled); },
    toast() {},
  });
  assert.deepEqual(calls.map(({ command }) => command), ["./webui-action.sh status"]);
  assert.deepEqual(edgeCalls, [true]);
  assertAllDisabled(harness.switches);
  harness.switches.ota.click();
  await ticks();
  assert.equal(calls.length, 1);
  status.resolve({ errno: 0, stdout: validStatus() });
  await ticks();
}

{
  const harness = await loadApp({
    moduleInfo: () => JSON.stringify({ path: moduleDir }),
    exec: () => Promise.resolve({ errno: 0, stdout: validStatus({ deviceStatus: "unknown", spaceStatus: "unknown", locked: "1" }) }),
    enableEdgeToEdge() {},
    toast() {},
  });
  assert.equal(harness.switches.device.disabled, true);
  assert.equal(harness.elements.get("#ota-status-value").textContent, "✅");
  assert.equal(harness.elements.get("#space-status-value").textContent, "❌");
  assert.equal(harness.elements.get("#device-status-value").textContent, "❌");
  assert.equal(harness.elements.get("#device-status-value").dataset.status, "unknown");
}

{
  const calls = [];
  const harness = await loadApp({
    moduleInfo: () => JSON.stringify({ path: moduleDir }),
    exec(command, options) {
      calls.push({ command, options });
      return Promise.resolve({ errno: 0, stdout: validStatus({ deviceStatus: "normal", spaceStatus: "normal", locked: "1" }) });
    },
    enableEdgeToEdge() {},
    toast() {},
  });
  assert.equal(harness.switches.device.disabled, true);
  assert.equal(harness.switches.device.getAttribute("aria-checked"), "true");
  assert.equal(harness.switches.device.classList.contains("is-locked"), true);
  assert.equal(harness.elements.get("#space-status-value").textContent, "∞");
  assert.equal(harness.elements.get("#device-status-value").textContent, "∞");
  harness.switches.device.click();
  await ticks();
  assert.deepEqual(calls.map(({ command }) => command), ["./webui-action.sh status"]);
}

{
  const action = deferred();
  const calls = [];
  const toasts = [];
  let statusCalls = 0;
  const harness = await loadApp({
    moduleInfo: () => JSON.stringify({ path: moduleDir }),
    exec(command, options) {
      calls.push({ command, options });
      if (command === "./webui-action.sh status") {
        statusCalls += 1;
        return Promise.resolve({ errno: 0, stdout: validStatus({ device: statusCalls > 1 ? "1" : "0" }) });
      }
      return action.promise;
    },
    enableEdgeToEdge() {},
    toast(message) { toasts.push(message); },
  });
  harness.switches.device.click();
  await ticks();
  assert.equal(calls[1].command, "./webui-action.sh set device 1");
  assert.deepEqual(calls[1].options, { cwd: moduleDir });
  assert.equal(harness.switches.device.disabled, true);
  assert.equal(harness.app.dataset.state, "action");
  action.resolve({ errno: 0, stdout: validStatus({ device: "1" }) });
  await ticks();
  assert.deepEqual(calls.map(({ command }) => command), [
    "./webui-action.sh status",
    "./webui-action.sh set device 1",
    "./webui-action.sh status",
  ]);
  assert.equal(harness.app.dataset.state, "success");
  assert.equal(harness.banner.textContent, "已保存，重启后生效");
  assert.deepEqual(toasts, ["已保存，重启后生效"]);
  assert.equal(harness.switches.device.disabled, false);
}

for (const failure of [
  { name: "nonzero action", result: { errno: 1, stdout: "", stderr: "拒绝" } },
  { name: "malformed action", result: { stdout: "" } },
]) {
  const calls = [];
  const harness = await loadApp({
    moduleInfo: () => JSON.stringify({ path: moduleDir }),
    exec(command, options) {
      calls.push({ command, options });
      if (command === "./webui-action.sh status") return Promise.resolve({ errno: 0, stdout: validStatus({ spaceStatus: "abnormal" }) });
      return Promise.resolve(failure.result);
    },
    enableEdgeToEdge() {},
    toast() {},
  });
  harness.switches.device.click();
  await ticks();
  assert.equal(harness.app.dataset.state, "error", failure.name);
  assert.match(harness.banner.textContent, /保存失败/);
  assert.equal(harness.switches.device.disabled, false);
  assert.equal(calls.filter(({ command }) => command === "./webui-action.sh set device 1").length, 1);
  harness.switches.device.click();
  await ticks();
  assert.equal(calls.filter(({ command }) => command === "./webui-action.sh set device 1").length, 2);
}

for (const failure of [
  { name: "malformed status", result: { errno: 0, stdout: "model=vivo" } },
  { name: "malformed bridge", result: { stdout: validStatus() } },
]) {
  const harness = await loadApp({
    moduleInfo: () => JSON.stringify({ path: moduleDir }),
    exec: () => Promise.resolve(failure.result),
    enableEdgeToEdge() {},
    toast() {},
  });
  assert.equal(harness.app.dataset.state, "error", failure.name);
  assert.match(harness.banner.textContent, /无法读取模块状态/);
  assertAllDisabled(harness.switches);
}

{
  const calls = [];
  const harness = await loadApp({
    exec(command, options) {
      calls.push({ command, options });
      return Promise.resolve({ errno: 0, stdout: validStatus({ deviceStatus: "unknown", spaceStatus: "unknown", locked: "1" }) });
    },
    enableEdgeToEdge() {},
    toast() {},
  });
  assert.deepEqual(calls, [{ command: "./webui-action.sh status", options: { cwd: moduleDir } }]);
  assert.equal(harness.app.dataset.state, "success");
  assert.equal(harness.switches.integrity.getAttribute("aria-checked"), "true");
  assert.equal(harness.switches.e2ee.getAttribute("aria-checked"), "true");
  assert.equal(harness.switches.gpsu.getAttribute("aria-checked"), "true");
  assert.equal(harness.elements.get("#gpsu-status-value").textContent, "✅");
}

{
  const calls = [];
  let statusCalls = 0;
  const harness = await loadApp({
    moduleInfo: () => JSON.stringify({ path: moduleDir }),
    exec(command, options) {
      calls.push({ command, options });
      if (command === "./webui-action.sh status") {
        statusCalls += 1;
        return Promise.resolve({ errno: 0, stdout: validStatus() }).then((result) => ({
          ...result,
          stdout: result.stdout.replace(/^gpsu=.*$/m, statusCalls > 1 ? "gpsu=0" : "gpsu=1"),
        }));
      }
      return Promise.resolve({ errno: 0, stdout: validStatus() });
    },
    enableEdgeToEdge() {},
    toast() {},
  });
  harness.switches.gpsu.click();
  await ticks();
  assert.equal(calls[1].command, "./webui-action.sh set gpsu 0");
  assert.equal(harness.switches.gpsu.getAttribute("aria-checked"), "false");
  assert.equal(harness.elements.get("#gpsu-status-value").textContent, "❌");
}

{
  const harness = await loadApp({
    moduleInfo: () => JSON.stringify({ path: moduleDir }),
    exec: () => Promise.resolve({ errno: 0, stdout: validStatus() }),
    enableEdgeToEdge() {},
    toast() {},
  });
  assert.equal(harness.documentElement.lang, "zh-CN");
  assert.equal(harness.document.title, "设备控制台");
  assert.equal(harness.banner.textContent, "模块状态已同步。");
  assert.equal(harness.navLabelNode.textContent, "功能");
  assert.equal(harness.languageSwitcher.getAttribute("aria-label"), "界面语言");
  assert.equal(harness.languageButtons[0].getAttribute("aria-pressed"), "false");
  assert.equal(harness.languageButtons[1].getAttribute("aria-pressed"), "true");
  assert.equal(harness.languageButtons[2].getAttribute("aria-pressed"), "false");
  assert.equal(harness.languageButtons[3].getAttribute("aria-pressed"), "false");

  harness.languageButtons[0].click();
  assert.equal(harness.documentElement.lang, "en");
  assert.equal(harness.document.title, "Device Console");
  assert.equal(harness.banner.textContent, "Module status synced.");
  assert.equal(harness.navLabelNode.textContent, "Functions");
  assert.equal(harness.languageSwitcher.getAttribute("aria-label"), "Interface language");
  assert.equal(harness.elements.get("#device-description").textContent, "Abnormal device configuration detected. You can enable notification repair as needed.");
  assert.equal(harness.elements.get("#device-switch-note").textContent, "Abnormal devices can be toggled manually");
  assert.equal(harness.elements.get("#model-value").textContent, "vivo X200 Pro");
  assert.equal(harness.languageButtons[0].getAttribute("aria-pressed"), "true");
  assert.equal(harness.languageButtons[1].getAttribute("aria-pressed"), "false");
  assert.equal(harness.storage.getItem("vivo_ota.language"), "en");

  harness.languageButtons[2].click();
  assert.equal(harness.documentElement.lang, "vi");
  assert.equal(harness.document.title, "Bảng điều khiển thiết bị");
  assert.equal(harness.banner.textContent, "Đã đồng bộ trạng thái mô-đun.");
  assert.equal(harness.navLabelNode.textContent, "Chức năng");
  assert.equal(harness.languageSwitcher.getAttribute("aria-label"), "Ngôn ngữ giao diện");
  assert.equal(harness.elements.get("#device-switch-note").textContent, "Thiết bị bất thường có thể chuyển đổi thủ công");
  assert.equal(harness.languageButtons[2].getAttribute("aria-pressed"), "true");
  assert.equal(harness.storage.getItem("vivo_ota.language"), "vi");

  harness.languageButtons[3].click();
  assert.equal(harness.documentElement.lang, "ru");
  assert.equal(harness.document.title, "Консоль устройства");
  assert.equal(harness.banner.textContent, "Состояние модуля синхронизировано.");
  assert.equal(harness.navLabelNode.textContent, "Функции");
  assert.equal(harness.languageSwitcher.getAttribute("aria-label"), "Язык интерфейса");
  assert.equal(harness.elements.get("#device-description").textContent, "Обнаружена ненормальная конфигурация устройства. При необходимости можно включить исправление уведомлений.");
  assert.equal(harness.elements.get("#device-switch-note").textContent, "Для аномальных устройств доступно ручное переключение");
  assert.equal(harness.languageButtons[3].getAttribute("aria-pressed"), "true");
  assert.equal(harness.languageButtons[2].getAttribute("aria-pressed"), "false");
  assert.equal(harness.storage.getItem("vivo_ota.language"), "ru");

  harness.languageButtons[1].click();
  assert.equal(harness.documentElement.lang, "zh-CN");
  assert.equal(harness.document.title, "设备控制台");
  assert.equal(harness.banner.textContent, "模块状态已同步。");
  assert.equal(harness.storage.getItem("vivo_ota.language"), "zh");
}

{
  const harness = await loadApp({
    moduleInfo: () => JSON.stringify({ path: moduleDir }),
    exec: () => Promise.resolve({ errno: 0, stdout: validStatus({ deviceStatus: "unknown", spaceStatus: "unknown", locked: "1" }) }),
    enableEdgeToEdge() {},
    toast() {},
  }, "vi");
  assert.equal(harness.documentElement.lang, "vi");
  assert.equal(harness.document.title, "Bảng điều khiển thiết bị");
  assert.equal(harness.banner.textContent, "Đã đồng bộ trạng thái mô-đun.");
  assert.equal(harness.navLabelNode.textContent, "Chức năng");
  assert.equal(harness.languageButtons[2].getAttribute("aria-pressed"), "true");
  assert.equal(harness.languageButtons[1].getAttribute("aria-pressed"), "false");
  assert.equal(harness.languageButtons[3].getAttribute("aria-pressed"), "false");
  assert.equal(harness.elements.get("#device-description").textContent, "Không thể xác nhận trạng thái thiết bị. Thao tác này đã được khóa an toàn.");
}

{
  const harness = await loadApp({
    moduleInfo: () => JSON.stringify({ path: moduleDir }),
    exec: () => Promise.resolve({ errno: 0, stdout: validStatus() }),
    enableEdgeToEdge() {},
    toast() {},
  }, "ru");
  assert.equal(harness.documentElement.lang, "ru");
  assert.equal(harness.document.title, "Консоль устройства");
  assert.equal(harness.banner.textContent, "Состояние модуля синхронизировано.");
  assert.equal(harness.languageButtons[3].getAttribute("aria-pressed"), "true");
  assert.equal(harness.storage.getItem("vivo_ota.language"), "ru");
}

{
  const harness = await loadApp({
    moduleInfo: () => JSON.stringify({ path: moduleDir }),
    exec: () => Promise.resolve({ errno: 0, stdout: "model=vivo" }),
    enableEdgeToEdge() {},
    toast() {},
  }, "en");
  assert.equal(harness.app.dataset.state, "error");
  assert.equal(harness.banner.textContent, "Unable to read module status: Missing status field");
  assertAllDisabled(harness.switches);
}

{
  const action = deferred();
  const toasts = [];
  const harness = await loadApp({
    moduleInfo: () => JSON.stringify({ path: moduleDir }),
    exec(command) {
      if (command === "./webui-action.sh status") {
        return Promise.resolve({ errno: 0, stdout: validStatus() });
      }
      return action.promise;
    },
    enableEdgeToEdge() {},
    toast(message) { toasts.push(message); },
  }, "en");
  harness.switches.device.click();
  await ticks();
  assert.equal(harness.switches.device.disabled, true);
  action.resolve({ errno: 1, stdout: "", stderr: "denied" });
  await ticks();
  assert.equal(harness.banner.textContent, "Save failed: denied");
  assert.deepEqual(toasts, ["Save failed"]);
  assert.equal(harness.switches.device.disabled, false);
}

{
  const harness = await loadApp({
    moduleInfo: () => JSON.stringify({ path: moduleDir }),
    exec: () => Promise.resolve({ errno: 0, stdout: validStatus() }),
    enableEdgeToEdge() {},
    toast() {},
  }, "vi");
  harness.languageButtons[0].click();
  assert.equal(harness.languageButtons[0].getAttribute("aria-pressed"), "true");
  assert.equal(harness.storage.getItem("vivo_ota.language"), "en");
}

console.log("WebUI app integration passed");
