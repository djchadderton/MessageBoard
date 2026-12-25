import { Controller } from "@hotwired/stimulus"

const BOTTOM_THRESHOLD = 4

export default class extends Controller {
  static targets = ["divider"]
  static values = {
    readUrl: String,
    hasUnread: Boolean
  }

  connect() {
    this.abortController = null
    this.readRequested = false
    this.readCompleted = false
    this.positionAtInitialPoint()
  }

  disconnect() {
    if (this.abortController) {
      this.abortController.abort()
      this.abortController = null
    }
  }

  handleScroll() {
    if (this.atBottom()) this.markRead()
  }

  positionAtInitialPoint() {
    if (this.hasDividerTarget) {
      const containerTop = this.element.getBoundingClientRect().top
      const dividerTop = this.dividerTarget.getBoundingClientRect().top
      const target = this.element.scrollTop + dividerTop - containerTop - 16
      this.element.scrollTop = Math.max(0, target)
    } else {
      this.element.scrollTop = this.element.scrollHeight
    }
  }

  atBottom() {
    const remaining = this.element.scrollHeight - this.element.scrollTop - this.element.clientHeight
    return remaining <= BOTTOM_THRESHOLD
  }

  markRead() {
    if (!this.hasUnreadValue || this.readCompleted || this.readRequested) return

    const url = this.readUrlValue
    if (!url) return

    this.readRequested = true
    const controller = new AbortController()
    this.abortController = controller

    const headers = { Accept: "text/vnd.turbo-stream.html" }
    const csrfToken = document.querySelector("meta[name='csrf-token']")?.content
    if (csrfToken) headers["X-CSRF-Token"] = csrfToken

    fetch(url, {
      method: "POST",
      headers,
      credentials: "same-origin",
      signal: controller.signal
    })
      .then((response) => {
        if (!response.ok) throw new Error(`Could not mark channel read (${response.status})`)
        return response.text()
      })
      .then((html) => {
        if (this.abortController !== controller) return
        this.abortController = null
        this.readRequested = false
        this.readCompleted = true

        if (html.trim() && window.Turbo?.renderStreamMessage) {
          window.Turbo.renderStreamMessage(html)
        }
      })
      .catch((error) => {
        if (error.name === "AbortError") return
        if (this.abortController !== controller) return
        this.abortController = null
        this.readRequested = false
      })
  }
}
