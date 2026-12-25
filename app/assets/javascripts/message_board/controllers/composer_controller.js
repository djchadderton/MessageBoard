import { Controller } from "@hotwired/stimulus"

const MENTION_TOKEN = /(^|[^\p{L}\p{N}_@])@([\p{L}\p{N}_.-]*)$/u
const DEBOUNCE_MS = 120

function initials(name) {
  const letters = (name || "").match(/[\p{L}\p{N}]/gu) || []
  return (letters.slice(0, 2).join("") || "?").toUpperCase()
}

export default class extends Controller {
  static targets = ["input", "menu"]

  connect() {
    this.suggestions = []
    this.activeIndex = -1
    this.open = false
    this.loading = false
    this.timer = null
    this.abortController = null
    this.requestId = 0
  }

  disconnect() {
    this.cancelPending()
  }

  beforeCache() {
    this.hideMenu()
  }

  handleInput(event) {
    if (event && event.target !== this.inputTarget) return
    this.refreshMentions()
  }

  handleKeydown(event) {
    const input = event.target
    if (input !== this.inputTarget) return
    if (event.isComposing || event.keyCode === 229) return

    if (this.open) {
      if (event.key === "Escape") {
        event.preventDefault()
        this.hideMenu()
        return
      }

      if (event.key === "ArrowDown" || event.key === "ArrowUp") {
        if (this.suggestions.length > 0) {
          event.preventDefault()
          const delta = event.key === "ArrowDown" ? 1 : -1
          this.setActiveIndex(this.activeIndex + delta)
          return
        }
      }

      if ((event.key === "Enter" || event.key === "Tab") && !event.shiftKey &&
          this.suggestions.length > 0) {
        event.preventDefault()
        this.selectSuggestion(this.activeIndex >= 0 ? this.activeIndex : 0)
        return
      }

      if (event.key === "Enter" && !event.shiftKey && this.loading) {
        event.preventDefault()
        return
      }
    }

    if (event.key === "Enter") {
      event.preventDefault()
      this.hideMenu()
      this.submitComposer()
    }
  }

  handleFocusIn(event) {
    if (event.target !== this.inputTarget) return
    if (this.mentionAtCaret()) this.refreshMentions()
  }

  handleFocusOut(event) {
    const next = event.relatedTarget
    if (next instanceof Node && this.element.contains(next)) return

    window.setTimeout(() => {
      if (!this.element.isConnected) return
      const active = document.activeElement
      if (active instanceof Node && this.element.contains(active)) return
      this.hideMenu()
    }, 0)
  }

  handleMenuMousedown(event) {
    const target = event.target
    if (!(target instanceof Element)) return
    const option = target.closest("[data-mb-mention-option]")
    if (option && this.menuTarget.contains(option)) event.preventDefault()
  }

  handleMenuClick(event) {
    const target = event.target
    if (!(target instanceof Element)) return
    const option = target.closest("[data-mb-mention-option]")
    if (!option || !this.menuTarget.contains(option)) return

    event.preventDefault()
    this.selectSuggestion(Number(option.dataset.mbMentionOption))
  }

  handleWindowClick(event) {
    if (event.defaultPrevented) return
    const target = event.target
    if (!(target instanceof Element)) return
    if (!this.element.contains(target)) this.hideMenu()
  }

  refreshMentions() {
    this.cancelPending()

    const mention = this.mentionAtCaret()
    if (!mention) {
      this.hideMenu()
      return
    }

    this.suggestions = []
    this.activeIndex = -1
    this.loading = true
    this.showStatus("Searching people…")

    const query = mention.query
    this.timer = window.setTimeout(() => {
      this.timer = null
      if (!this.element.isConnected) return
      this.fetchSuggestions(query)
    }, DEBOUNCE_MS)
  }

  mentionAtCaret(input = this.inputTarget) {
    const caret = input.selectionStart
    if (caret === null || caret === undefined) return null

    const match = input.value.slice(0, caret).match(MENTION_TOKEN)
    if (!match) return null

    return {
      query: match[2],
      start: match.index + match[1].length,
      end: caret
    }
  }

  cancelPending() {
    if (this.timer) {
      window.clearTimeout(this.timer)
      this.timer = null
    }
    if (this.abortController) {
      this.abortController.abort()
      this.abortController = null
    }
    this.requestId += 1
  }

  hideMenu() {
    this.cancelPending()
    this.open = false
    this.loading = false
    this.activeIndex = -1
    this.suggestions = []
    this.menuTarget.hidden = true
    this.menuTarget.replaceChildren()
    this.inputTarget.setAttribute("aria-expanded", "false")
    this.inputTarget.removeAttribute("aria-activedescendant")
  }

  showStatus(message) {
    const status = document.createElement("div")
    status.className = "mb-composer__mention-status"
    status.textContent = message
    this.menuTarget.replaceChildren(status)
    this.menuTarget.hidden = false
    this.open = true
    this.inputTarget.setAttribute("aria-expanded", "true")
    this.inputTarget.removeAttribute("aria-activedescendant")
  }

  renderSuggestions() {
    if (this.suggestions.length === 0) {
      this.activeIndex = -1
      this.loading = false
      this.inputTarget.removeAttribute("aria-activedescendant")
      this.showStatus("No matching people.")
      return
    }

    const fragment = document.createDocumentFragment()
    this.suggestions.forEach((suggestion, index) => {
      const option = document.createElement("button")
      option.type = "button"
      option.id = `mb-mention-option-${index}`
      option.className = "mb-composer__mention-option"
      option.dataset.mbMentionOption = String(index)
      option.setAttribute("role", "option")
      option.setAttribute("aria-selected", index === this.activeIndex ? "true" : "false")

      const icon = document.createElement("span")
      icon.className = "mb-composer__mention-icon"
      icon.setAttribute("aria-hidden", "true")
      icon.textContent = suggestion.kind === "channel" ? "@" : initials(suggestion.name)

      const identity = document.createElement("span")
      identity.className = "mb-composer__mention-identity"

      const name = document.createElement("span")
      name.className = "mb-composer__mention-name"
      name.textContent = suggestion.name || suggestion.handle

      const handle = document.createElement("span")
      handle.className = "mb-composer__mention-handle"
      handle.textContent = `@${suggestion.handle}`

      identity.append(name, handle)
      option.append(icon, identity)
      fragment.append(option)
    })

    this.menuTarget.replaceChildren(fragment)
    this.menuTarget.hidden = false
    this.open = true
    this.loading = false
    this.inputTarget.setAttribute("aria-expanded", "true")
    this.setActiveIndex(Math.max(this.activeIndex, 0))
  }

  setActiveIndex(index) {
    if (this.suggestions.length === 0) {
      this.activeIndex = -1
      this.inputTarget.removeAttribute("aria-activedescendant")
      return
    }

    const wrapped = (index + this.suggestions.length) % this.suggestions.length
    this.activeIndex = wrapped
    const options = this.menuTarget.querySelectorAll("[data-mb-mention-option]")
    options.forEach((option, optionIndex) => {
      const active = optionIndex === wrapped
      option.classList.toggle("is-active", active)
      option.setAttribute("aria-selected", active ? "true" : "false")
      if (active) {
        this.inputTarget.setAttribute("aria-activedescendant", option.id)
        option.scrollIntoView({ block: "nearest" })
      }
    })
  }

  fetchSuggestions(query) {
    const baseUrl = this.element.dataset.mbMentionUrl
    if (!baseUrl) return

    if (this.abortController) this.abortController.abort()
    const controller = new AbortController()
    this.abortController = controller
    const requestId = ++this.requestId
    this.timer = null

    const url = new URL(baseUrl, window.location.origin)
    url.searchParams.set("q", query)
    this.loading = true

    fetch(url.toString(), {
      headers: { Accept: "application/json" },
      credentials: "same-origin",
      signal: controller.signal
    })
      .then((response) => {
        if (!response.ok) throw new Error(`Mention search failed (${response.status})`)
        return response.json()
      })
      .then((data) => {
        if (this.abortController !== controller || this.requestId !== requestId) return
        this.abortController = null
        this.suggestions = Array.isArray(data.suggestions) ? data.suggestions : []
        this.activeIndex = this.suggestions.length > 0 ? 0 : -1
        this.renderSuggestions()
      })
      .catch((error) => {
        if (error.name === "AbortError") return
        if (this.abortController !== controller || this.requestId !== requestId) return
        this.abortController = null
        this.loading = false
        this.suggestions = []
        this.activeIndex = -1
        this.showStatus("Could not load mention suggestions.")
      })
  }

  selectSuggestion(index) {
    const suggestion = this.suggestions[index]
    if (!suggestion) return

    const input = this.inputTarget
    const mention = this.mentionAtCaret(input)
    if (!mention) {
      this.hideMenu()
      return
    }

    const insertion = `@${suggestion.handle} `
    const before = input.value.slice(0, mention.start)
    const after = input.value.slice(mention.end)
    input.value = before + insertion + after
    const caret = before.length + insertion.length
    input.setSelectionRange(caret, caret)
    this.hideMenu()
    input.focus()
    input.dispatchEvent(new Event("input", { bubbles: true }))
  }

  submitComposer() {
    if (typeof this.element.requestSubmit === "function") {
      this.element.requestSubmit()
    } else {
      this.element.submit()
    }
  }
}
