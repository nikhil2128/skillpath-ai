// If you want to use Phoenix channels, run `mix help phx.gen.channel`
// to get started and then uncomment the line below.
// import "./user_socket.js"

// You can include dependencies in two ways.
//
// The simplest option is to put them in assets/vendor and
// import them using relative paths:
//
//     import "../vendor/some-package.js"
//
// Alternatively, you can `npm install some-package --prefix assets` and import
// them using a path starting with the package name:
//
//     import "some-package"
//
// If you have dependencies that try to import CSS, esbuild will generate a separate `app.css` file.
// To load it, simply add a second `<link>` to your `root.html.heex` file.

// Include phoenix_html to handle method=PUT/DELETE in forms and buttons.
import "phoenix_html"
// Establish Phoenix Socket and LiveView configuration.
import {Socket} from "phoenix"
import {LiveSocket} from "phoenix_live_view"
import {hooks as colocatedHooks} from "phoenix-colocated/skillpath_ai"
import topbar from "../vendor/topbar"

// Type-to-filter for a <select>. The server always renders the full option list;
// this hook narrows what is shown and re-applies the filter after LiveView patches.
// The currently selected option and the placeholder (empty value) always stay visible.
const SearchableSelect = {
  mounted() {
    this.search = document.getElementById(`${this.el.id}_search`)
    if (!this.search) return
    this.capture()
    this.search.addEventListener("input", () => this.apply())
    this.search.addEventListener("keydown", (e) => {
      if (e.key !== "Enter") return
      e.preventDefault() // never submit the form from the filter box
      const match = this.matches().find((o) => o.value !== "")
      if (match) {
        this.el.value = match.value
        this.el.dispatchEvent(new Event("input", {bubbles: true}))
        this.el.dispatchEvent(new Event("change", {bubbles: true}))
        this.search.value = ""
        this.apply()
      }
    })
  },
  updated() {
    if (!this.search) return
    this.capture()
    this.apply()
  },
  capture() {
    this.all = Array.from(this.el.options).map((o) => ({value: o.value, text: o.text}))
  },
  matches() {
    const query = this.search.value.trim().toLowerCase()
    return this.all.filter((o) => o.value === "" || o.text.toLowerCase().includes(query))
  },
  apply() {
    const selected = this.el.value
    const keep = this.matches()
    if (!keep.some((o) => o.value === selected)) {
      const current = this.all.find((o) => o.value === selected)
      if (current) keep.push(current)
    }
    const options = keep.map((o) => {
      const option = new Option(o.text, o.value, false, o.value === selected)
      return option
    })
    this.el.replaceChildren(...options)
    this.el.value = selected
    this.search.setAttribute("aria-description", `${keep.filter((o) => o.value !== "").length} matching`)
  },
}

const csrfToken = document.querySelector("meta[name='csrf-token']").getAttribute("content")
const liveSocket = new LiveSocket("/live", Socket, {
  longPollFallbackMs: 2500,
  params: {_csrf_token: csrfToken},
  hooks: {...colocatedHooks, SearchableSelect},
})

// Show progress bar on live navigation and form submits
topbar.config({barColors: {0: "#29d"}, shadowColor: "rgba(0, 0, 0, .3)"})
window.addEventListener("phx:page-loading-start", _info => topbar.show(300))
window.addEventListener("phx:page-loading-stop", _info => topbar.hide())

// connect if there are any LiveViews on the page
liveSocket.connect()

// expose liveSocket on window for web console debug logs and latency simulation:
// >> liveSocket.enableDebug()
// >> liveSocket.enableLatencySim(1000)  // enabled for duration of browser session
// >> liveSocket.disableLatencySim()
window.liveSocket = liveSocket

// The lines below enable quality of life phoenix_live_reload
// development features:
//
//     1. stream server logs to the browser console
//     2. click on elements to jump to their definitions in your code editor
//
if (process.env.NODE_ENV === "development") {
  window.addEventListener("phx:live_reload:attached", ({detail: reloader}) => {
    // Enable server log streaming to client.
    // Disable with reloader.disableServerLogs()
    reloader.enableServerLogs()

    // Open configured PLUG_EDITOR at file:line of the clicked element's HEEx component
    //
    //   * click with "c" key pressed to open at caller location
    //   * click with "d" key pressed to open at function component definition location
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

