import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  connect() {
    const currentUserId = this.currentUserId()
    if (!currentUserId) return

    const mentionedIds = (this.element.dataset.mbMentionedUserIds || "")
      .split(",")
      .filter((id) => id.length > 0)
    if (!mentionedIds.includes(currentUserId)) return

    this.element.classList.add("mb-message--mention")
    const meta = this.element.querySelector(".mb-message__meta")
    if (!meta || meta.querySelector(".mb-message__mention")) return

    const marker = document.createElement("span")
    marker.className = "mb-message__mention"
    marker.textContent = "Tagged you"
    meta.append(marker)
  }

  currentUserId() {
    const element = document.querySelector("[data-mb-current-user-id]")
    return element ? element.dataset.mbCurrentUserId : null
  }
}
