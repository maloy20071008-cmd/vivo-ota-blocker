import { assertBridgeResult, waitForKernelSUBridge } from "./kernelsu.js";
import {
  DEFAULT_LANGUAGE,
  LANGUAGE_STORAGE_KEY,
  languageTag,
  normalizeLanguage,
  translate,
} from "./i18n.js";
import {
  ACTIONS,
  ALLOWED_ACTIONS,
  canMutate,
  createLifecycle,
  isInteractionDisabled,
  isTrustedModuleDir,
  parseStatus,
  reduceLifecycle,
  selectMutationAction,
} from "./state.js";

let bridge = null;
const DEFAULT_MODULE_DIR = "/data/adb/modules/block_vivo_ota";
const app = document.querySelector("#app");
const banner = document.querySelector("#state-banner");
const controls = Object.freeze({
  ota: document.querySelector("#ota-switch"),
  gpsu: document.querySelector("#gpsu-switch"),
  space: document.querySelector("#space-switch"),
  device: document.querySelector("#device-switch"),
  integrity: document.querySelector("#integrity-switch"),
  e2ee: document.querySelector("#e2ee-switch"),
});
const values = Object.freeze({
  model: document.querySelector("#model-value"),
  version: document.querySelector("#version-value"),
  root: document.querySelector("#root-value"),
  otaStatus: document.querySelector("#ota-status-value"),
  gpsuStatus: document.querySelector("#gpsu-status-value"),
  spaceStatus: document.querySelector("#space-status-value"),
  deviceStatus: document.querySelector("#device-status-value"),
  integrityStatus: document.querySelector("#integrity-status-value"),
  e2eeStatus: document.querySelector("#e2ee-status-value"),
  deviceDescription: document.querySelector("#device-description"),
  deviceNote: document.querySelector("#device-switch-note"),
});
const languageButtons = [...document.querySelectorAll("[data-language]")];

const state = {
  moduleDir: "",
  status: {},
  lifecycle: createLifecycle(),
  requestId: 0,
  language: DEFAULT_LANGUAGE,
};

const tr = (key, params) => translate(state.language, key, params);

const codedError = (code, message) => {
  const error = new Error(message);
  error.code = code;
  return error;
};

const errorDetails = (error) => {
  if (error && typeof error === "object" && typeof error.code === "string" && error.code) {
    return { error: error.message || "", errorCode: error.code };
  }
  const message = error instanceof Error ? error.message : String(error ?? "");
  return { error: message, errorCode: "" };
};

const setText = (element, text) => {
  element.textContent = String(text);
};

const setBanner = (message, kind = "loading") => {
  app.dataset.state = kind;
  banner.dataset.kind = kind;
  setText(banner, message);
};

const bannerMessage = () => {
  const { messageKey, errorCode, errorText } = state.lifecycle;
  if (messageKey === "banner.loadFailed" || messageKey === "banner.actionFailed") {
    const detail = errorCode ? tr(errorCode) : (errorText || tr("errors.unknown"));
    return tr(messageKey, { error: detail });
  }
  return tr(messageKey || "banner.loading");
};

const renderBanner = () => {
  setBanner(bannerMessage(), state.lifecycle.phase);
};

const transition = (event) => {
  state.lifecycle = reduceLifecycle(state.lifecycle, event);
  renderBanner();
  renderStatus();
};

const setStatusSymbol = (element, enabled, status = enabled ? "on" : "off") => {
  setText(element, enabled ? "✅" : "❌");
  element.dataset.status = status;
};

const setDetectionSymbol = (element, detection, enabled) => {
  if (detection === "normal") {
    setText(element, "∞");
    element.dataset.status = "normal";
    return;
  }
  setStatusSymbol(element, detection === "abnormal" && enabled, detection === "unknown" ? "unknown" : undefined);
};

const setSwitch = (name, checked, disabled = false, locked = false) => {
  const control = controls[name];
  control.setAttribute("aria-checked", String(Boolean(checked)));
  control.classList.toggle("is-on", Boolean(checked));
  control.classList.toggle("is-locked", locked);
  control.disabled = disabled;
};

const renderStatus = () => {
  const current = state.status;
  const demo = Boolean(state.lifecycle.demo);
  const normalLocked = current.device_status === "normal";
  const unknownLocked = current.device_status === "unknown" || current.device_ui_locked === "1";

  setText(values.model, demo ? tr("demo.model") : current.model || tr("status.unknownDevice"));
  setText(values.version, demo ? tr("demo.version") : current.version || tr("status.unknownVersion"));
  setText(values.root, demo ? tr("demo.root") : current.root || tr("status.connected"));
  setStatusSymbol(values.otaStatus, current.ota === "1");
  setStatusSymbol(values.gpsuStatus, current.gpsu === "1");
  setDetectionSymbol(values.spaceStatus, current.space_status, current.space === "1");
  if (normalLocked) {
    setDetectionSymbol(values.deviceStatus, "normal", current.device === "1");
  } else if (current.device_status === "unknown") {
    setDetectionSymbol(values.deviceStatus, "unknown", false);
  } else {
    setDetectionSymbol(values.deviceStatus, "abnormal", current.device === "1");
  }

  const interactionsDisabled = isInteractionDisabled(state.lifecycle);
  setSwitch("ota", current.ota === "1", interactionsDisabled);
  setSwitch("gpsu", current.gpsu === "1", interactionsDisabled);
  setSwitch("space", current.space === "1", interactionsDisabled);
  setSwitch("integrity", current.integrity === "1", interactionsDisabled);
  setSwitch("e2ee", current.e2ee === "1", interactionsDisabled);
  setSwitch("device", normalLocked || current.device === "1", interactionsDisabled || normalLocked || unknownLocked, normalLocked);
  setStatusSymbol(values.integrityStatus, current.integrity === "1");
  setStatusSymbol(values.e2eeStatus, current.e2ee === "1");

  if (normalLocked) {
    setText(values.deviceDescription, tr("status.normalDescription"));
    setText(values.deviceNote, "");
  } else if (unknownLocked) {
    setText(values.deviceDescription, tr("status.unknownDescription"));
    setText(values.deviceNote, tr("status.unknownNote"));
  } else {
    setText(values.deviceDescription, tr("status.abnormalDescription"));
    setText(values.deviceNote, tr("status.abnormalNote"));
  }
};

const showDemo = () => {
  state.status = {
    model: "",
    version: "",
    root: "",
    ota: "1",
    gpsu: "1",
    space: "0",
    space_status: "unknown",
    device: "0",
    device_status: "unknown",
    device_ui_locked: "1",
    integrity: "1",
    e2ee: "1",
  };
  transition({ type: "BRIDGE_MISSING" });
};

const runAction = async (action) => {
  if (!state.moduleDir || !ALLOWED_ACTIONS.has(action)) {
    throw codedError("errors.moduleNotReady", "模块操作尚未就绪");
  }
  const request = ++state.requestId;
  const result = assertBridgeResult(await bridge.exec(action, { cwd: state.moduleDir }));
  return { request, status: parseStatus(result.stdout) };
};

const refreshStatus = async () => {
  const response = await runAction(ACTIONS.status);
  if (response.request !== state.requestId) return false;
  state.status = response.status;
  renderStatus();
  return true;
};

const mutationState = () => ({ ...state.lifecycle, moduleDir: state.moduleDir, status: state.status });

const handleToggle = async (name) => {
  if (!canMutate(mutationState(), name)) return;
  const normalLocked = name === "device" && state.status.device_status === "normal";
  const unknownLocked = name === "device" && (state.status.device_status === "unknown" || state.status.device_ui_locked === "1");
  if (normalLocked || unknownLocked) {
    return;
  }

  const isOn = controls[name].getAttribute("aria-checked") === "true";
  const action = selectMutationAction(mutationState(), name, isOn);
  if (!action) return;

  transition({ type: "ACTION_START" });
  try {
    await runAction(action);
    await refreshStatus();
    transition({ type: "ACTION_SUCCESS" });
    bridge.toast(tr("toast.saved"));
  } catch (error) {
    transition({ type: "ACTION_FAILURE", ...errorDetails(error) });
    bridge.toast(tr("toast.failed"));
  }
};

const activateTab = (name) => {
  for (const button of document.querySelectorAll("[role=tab]")) {
    const active = button.dataset.tab === name;
    button.classList.toggle("is-active", active);
    button.setAttribute("aria-selected", String(active));
    button.tabIndex = active ? 0 : -1;
  }
  for (const panel of document.querySelectorAll("[data-panel]")) {
    const active = panel.dataset.panel === name;
    panel.classList.toggle("is-active", active);
    panel.hidden = !active;
  }
};

const readStoredLanguage = () => {
  try {
    return normalizeLanguage(globalThis.localStorage?.getItem(LANGUAGE_STORAGE_KEY));
  } catch (error) {
    return DEFAULT_LANGUAGE;
  }
};

const storeLanguage = (language) => {
  try {
    globalThis.localStorage?.setItem(LANGUAGE_STORAGE_KEY, language);
  } catch (error) {
    // Storage can be unavailable in private or restricted WebView contexts.
  }
};

const applyTranslations = () => {
  if (document.documentElement) {
    document.documentElement.lang = languageTag(state.language);
  }
  document.title = tr("app.documentTitle");
  for (const node of document.querySelectorAll("[data-i18n]")) {
    setText(node, tr(node.dataset.i18n));
  }
  for (const node of document.querySelectorAll("[data-i18n-aria-label]")) {
    node.setAttribute("aria-label", tr(node.dataset.i18nAriaLabel));
  }
  for (const button of languageButtons) {
    const active = button.dataset.language === state.language;
    button.classList.toggle("is-active", active);
    button.setAttribute("aria-pressed", String(active));
  }
  renderBanner();
  renderStatus();
};

const selectLanguage = (value) => {
  const next = normalizeLanguage(value);
  if (next === state.language) return;
  state.language = next;
  storeLanguage(next);
  applyTranslations();
};

for (const button of languageButtons) {
  button.addEventListener("click", () => selectLanguage(button.dataset.language));
}
for (const [name, control] of Object.entries(controls)) {
  control.addEventListener("click", () => handleToggle(name));
}
const tabButtons = [...document.querySelectorAll("[role=tab]")];
for (const button of tabButtons) {
  button.addEventListener("click", () => activateTab(button.dataset.tab));
  button.addEventListener("keydown", (event) => {
    const currentIndex = tabButtons.indexOf(button);
    let nextIndex = null;
    if (event.key === "ArrowRight") nextIndex = (currentIndex + 1) % tabButtons.length;
    if (event.key === "ArrowLeft") nextIndex = (currentIndex - 1 + tabButtons.length) % tabButtons.length;
    if (event.key === "Home") nextIndex = 0;
    if (event.key === "End") nextIndex = tabButtons.length - 1;
    if (nextIndex === null) return;
    event.preventDefault();
    activateTab(tabButtons[nextIndex].dataset.tab);
    tabButtons[nextIndex].focus();
  });
}

const resolveModuleDir = async () => {
  let info = null;
  try {
    const raw = await bridge.moduleInfo();
    info = raw ? (typeof raw === "string" ? JSON.parse(raw) : raw) : null;
  } catch (error) {
    info = null;
  }
  const candidates = [info?.path, info?.moduleDir, info?.dir, DEFAULT_MODULE_DIR];
  const moduleDir = candidates.find(isTrustedModuleDir);
  if (!moduleDir) throw codedError("errors.trustedModuleDir", "未获取到可信模块目录");
  return moduleDir;
};

const initialise = async () => {
  state.language = readStoredLanguage();
  applyTranslations();
  transition({ type: "LOAD_START" });
  bridge = await waitForKernelSUBridge();
  if (!bridge) {
    showDemo();
    return;
  }

  bridge.enableEdgeToEdge();
  try {
    state.moduleDir = await resolveModuleDir();
    await refreshStatus();
    transition({ type: "LOAD_SUCCESS" });
  } catch (error) {
    transition({ type: "LOAD_FAILURE", ...errorDetails(error) });
  }
};

initialise();
