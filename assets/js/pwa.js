// 方言ポーチ — PWA クライアント配線
//   1. Service Worker 登録
//   2. アプリ更新の検知 →「更新」トースト → リロード
//   3. インストール案内（Android/PC は beforeinstallprompt、iOS は手動手順）
// 見た目は app.css の .pwa-notes / .pwa-note。

const INSTALL_DISMISS_KEY = "pwa:install-dismissed";
const VISITS_KEY = "pwa:visits";

// ── 表示抑制の判定 ─────────────────────────────────────────
const isStandalone = () =>
  window.matchMedia("(display-mode: standalone)").matches ||
  window.navigator.standalone === true;

const isIOS = () =>
  /iphone|ipad|ipod/i.test(navigator.userAgent) ||
  (navigator.platform === "MacIntel" && navigator.maxTouchPoints > 1);

const isIOSSafari = () =>
  isIOS() && /safari/i.test(navigator.userAgent) &&
  !/crios|fxios|edgios/i.test(navigator.userAgent);

// 初めて来た人の読みものに、インストールの案内を被せない。2 回目の訪問から出す。
function isReturning() {
  let visits = Number(localStorage.getItem(VISITS_KEY));
  if (!sessionStorage.getItem(VISITS_KEY)) {
    sessionStorage.setItem(VISITS_KEY, "1");
    localStorage.setItem(VISITS_KEY, ++visits);
  }
  return visits > 1;
}

// ── 案内の札 ───────────────────────────────────────────────
function dismissNote(id) {
  document.getElementById(id)?.remove();
}

// buttons: [文, 押したときの処理, 主ボタンか]
function showNote(id, message, buttons) {
  dismissNote(id);
  let host = document.querySelector(".pwa-notes");
  if (!host) {
    host = document.createElement("div");
    host.className = "pwa-notes";
    document.body.appendChild(host);
  }
  const note = document.createElement("div");
  note.id = id;
  note.className = "pwa-note";
  note.setAttribute("role", "status");
  note.innerHTML = `<span>${message}</span><span class="pwa-note__buttons"></span>`;
  for (const [label, onClick, primary] of buttons) {
    const button = document.createElement("button");
    button.type = "button";
    button.className = `btn ${primary ? "btn--primary" : "btn--ghost"}`;
    button.textContent = label;
    button.addEventListener("click", onClick);
    note.lastElementChild.appendChild(button);
  }
  host.appendChild(note);
}

// 「更新」を押したタブだけ、新しい版で読み直す。ほかのタブや初めての訪問では
// 読み直さない（書きかけの投稿が消えるため）。
let updateRequested = false;

// ── 更新の案内 ─────────────────────────────────────────────
function showUpdateToast(worker) {
  showNote("pwa-update", "新しい版があります", [
    ["あとで", () => dismissNote("pwa-update")],
    ["更新", () => {
      // ほかのタブで先に「更新」が押されていると、もう切り替わっていて知らせは来ない。
      if (worker.state === "activated") return window.location.reload();
      updateRequested = true;
      worker.postMessage({ type: "SKIP_WAITING" });
    }, true],
  ]);
}

// ── インストール案内 ───────────────────────────────────────
function dismissInstall() {
  localStorage.setItem(INSTALL_DISMISS_KEY, "1");
  dismissNote("pwa-install");
}

function showInstallBanner(deferredPrompt) {
  if (localStorage.getItem(INSTALL_DISMISS_KEY) === "1") return;
  showNote("pwa-install", "方言ポーチをホーム画面に追加できます", [
    ["閉じる", dismissInstall],
    ["追加", () => { dismissNote("pwa-install"); deferredPrompt.prompt(); }, true],
  ]);
}

// iOS Safari には beforeinstallprompt が無いので、手順を文で案内する
function showIOSInstallHint() {
  if (localStorage.getItem(INSTALL_DISMISS_KEY) === "1") return;
  showNote("pwa-install", "共有ボタンの「ホーム画面に追加」で、アプリのように使えます", [
    ["閉じる", dismissInstall],
  ]);
}

// ── 起動 ───────────────────────────────────────────────────
export function initPWA() {
  if (!("serviceWorker" in navigator)) return;
  const canSuggestInstall = isReturning() && !isStandalone();

  // インストール案内（Android/PC）
  window.addEventListener("beforeinstallprompt", (e) => {
    e.preventDefault();
    if (canSuggestInstall) showInstallBanner(e);
  });
  window.addEventListener("appinstalled", dismissInstall);

  // iOS Safari は beforeinstallprompt が無いので手動手順を案内
  if (isIOSSafari() && canSuggestInstall) {
    window.addEventListener("load", () => setTimeout(showIOSInstallHint, 1500));
  }

  navigator.serviceWorker.addEventListener("controllerchange", () => {
    if (updateRequested) window.location.reload();
  });

  window.addEventListener("load", async () => {
    try {
      const reg = await navigator.serviceWorker.register("/sw.js");

      // 既に待機中の新バージョンがあれば即案内
      if (reg.waiting && navigator.serviceWorker.controller) {
        showUpdateToast(reg.waiting);
      }

      // 新バージョンの install を検知
      reg.addEventListener("updatefound", () => {
        const nw = reg.installing;
        if (!nw) return;
        nw.addEventListener("statechange", () => {
          if (nw.state === "installed" && navigator.serviceWorker.controller) {
            showUpdateToast(nw);
          }
        });
      });
    } catch (_e) {
      // 登録失敗は致命的でないため握りつぶす
    }
  });
}
