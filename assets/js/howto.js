// 使い方の見本（ホームの #howto）。ここは場面の切り替えだけ。動きは app.css。
// data-play：on＝次々に進む、still＝止まっている、hold＝選んだ場面に留まる
export function initHowto() {
  const box = document.getElementById("howto")
  if (!box) return
  const tabs = [...box.querySelectorAll(".tab")]
  const scenes = [...box.querySelectorAll(".howto__scene")]
  const toggle = box.querySelector(".howto__toggle")

  const show = n => {
    tabs.forEach((tab, i) => tab.setAttribute("aria-pressed", i === n))
    scenes.forEach((scene, i) => scene.toggleAttribute("data-on", i === n))
  }
  const play = state => {
    box.dataset.play = state
    toggle.setAttribute("aria-label", state === "on" ? "見本を止める" : "見本を動かす")
  }

  if (matchMedia("(prefers-reduced-motion: reduce)").matches) play("hold")
  tabs.forEach((tab, i) => tab.addEventListener("click", () => { play("hold"); show(i) }))
  // 見本の絵は本物そっくりなので、押されたら本物へ
  scenes.forEach(scene => scene.firstElementChild.addEventListener("click", () => scene.querySelector("a.btn").click()))
  toggle.addEventListener("click", () => play(box.dataset.play === "on" ? "still" : "on"))
  box.addEventListener("animationend", e => {
    if (e.animationName === "howto-fill") show((tabs.indexOf(e.target) + 1) % tabs.length)
  })

  // 見えてから始める。画面の外では止めておく
  box.toggleAttribute("data-away", true)
  new IntersectionObserver(([entry]) => box.toggleAttribute("data-away", !entry.isIntersecting), {threshold: .5})
    .observe(box.querySelector(".howto__stage"))
}
