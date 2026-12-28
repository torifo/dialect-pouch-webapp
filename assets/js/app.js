import "phoenix_html"
import {Socket} from "phoenix"
import {LiveSocket} from "phoenix_live_view"
import topbar from "../vendor/topbar"
import {initPWA} from "./pwa.js"
import {initHowto} from "./howto.js"

const csrfToken = document.querySelector("meta[name='csrf-token']").getAttribute("content")
const liveSocket = new LiveSocket("/live", Socket, {
  longPollFallbackMs: 2500,
  params: {_csrf_token: csrfToken},
})

topbar.config({barColors: {0: "#A64A26"}, shadowColor: "rgba(0, 0, 0, .3)"})
window.addEventListener("phx:page-loading-start", _info => topbar.show(300))
window.addEventListener("phx:page-loading-stop", _info => topbar.hide())

liveSocket.connect()

initPWA()
initHowto()

// 「戻る」（data-back）は、来た頁へ戻す。検索の結果や一覧の位置を失わないため。
// このサイトの中から来ていないとき・新しいタブで開いたときは、リンク先へふつうに進む。
let pagesBehind = document.referrer.startsWith(location.origin + "/") ? 1 : 0
let currentPath = location.pathname
window.addEventListener("phx:navigate", ({detail: {pop, direction}}) => {
  if (location.pathname !== currentPath) pagesBehind += pop && direction === "backward" ? -1 : 1
  currentPath = location.pathname
})
window.addEventListener("click", e => {
  const plainClick = e.button === 0 && !e.metaKey && !e.ctrlKey && !e.shiftKey && !e.altKey
  if (history.length < 2 || pagesBehind < 1 || !plainClick || !e.target.closest("[data-back]")) return
  e.preventDefault()
  e.stopImmediatePropagation()
  history.back()
}, true)

// 開いてすぐ打てるように欄を選ぶ。指で使う端末ではキーボードが頁を隠すのでしない。
window.addEventListener("pouch:focus", e => {
  if (matchMedia("(hover: hover) and (pointer: fine)").matches) e.target.focus()
})

// 送り終えたフォームを空に戻す（push_event "reset"）
window.addEventListener("phx:reset", e => document.getElementById(e.detail.id)?.reset())

window.liveSocket = liveSocket

if (process.env.NODE_ENV === "development") {
  window.addEventListener("phx:live_reload:attached", ({detail: reloader}) => {
    reloader.enableServerLogs()

    let keyDown
    window.addEventListener("keydown", e => keyDown = e.key)
    window.addEventListener("keyup", _e => keyDown = null)
    window.addEventListener("click", e => {
      if(keyDown === "c"){
        e.preventDefault()
        e.stopImmediatePropagation()
        reloader.openEditorAtCaller(e.target)
      } else if(keyDown === "d"){
        e.preventDefault()
        e.stopImmediatePropagation()
        reloader.openEditorAtDef(e.target)
      }
    }, true)

    window.liveReloader = reloader
  })
}

