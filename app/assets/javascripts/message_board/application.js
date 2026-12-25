(() => {
  "use strict";

  const COMPOSER_SELECTOR = "textarea[data-composer='input']";
  const MENTION_TOKEN = /(^|[^\p{L}\p{N}_@])@([\p{L}\p{N}_.-]*)$/u;
  const MESSAGE_SELECTOR = "[data-mb-message]";
  const DEBOUNCE_MS = 120;

  let current = null;

  function mentionAtCaret(input) {
    const caret = input.selectionStart;
    if (caret === null || caret === undefined) return null;

    const match = input.value.slice(0, caret).match(MENTION_TOKEN);
    if (!match) return null;

    return {
      query: match[2],
      start: match.index + match[1].length,
      end: caret
    };
  }

  function composerFor(input) {
    return input.closest("form.mb-composer");
  }

  function stateFor(input) {
    if (current && current.input === input) return current;

    closeCurrent();
    const form = composerFor(input);
    const menu = form && form.querySelector("[data-mb-mention-menu]");
    if (!form || !menu) return null;

    current = {
      input,
      form,
      menu,
      url: form.dataset.mbMentionUrl,
      timer: null,
      controller: null,
      requestId: 0,
      suggestions: [],
      activeIndex: -1,
      open: false,
      loading: false
    };
    return current;
  }

  function cancelPending(state) {
    if (state.timer) {
      window.clearTimeout(state.timer);
      state.timer = null;
    }
    if (state.controller) {
      state.controller.abort();
      state.controller = null;
    }
    state.requestId += 1;
  }

  function closeCurrent() {
    if (!current) return;

    hideMenu(current);
    current = null;
  }

  function hideMenu(state) {
    cancelPending(state);
    state.open = false;
    state.loading = false;
    state.activeIndex = -1;
    state.suggestions = [];
    state.menu.hidden = true;
    state.menu.replaceChildren();
    state.input.setAttribute("aria-expanded", "false");
    state.input.removeAttribute("aria-activedescendant");
  }

  function showStatus(state, message) {
    const status = document.createElement("div");
    status.className = "mb-composer__mention-status";
    status.textContent = message;
    state.menu.replaceChildren(status);
    state.menu.hidden = false;
    state.open = true;
    state.input.setAttribute("aria-expanded", "true");
  }

  function initials(name) {
    const letters = (name || "").match(/[\p{L}\p{N}]/gu) || [];
    return (letters.slice(0, 2).join("") || "?").toUpperCase();
  }

  function renderSuggestions(state) {
    if (state.suggestions.length === 0) {
      state.activeIndex = -1;
      state.loading = false;
      state.input.removeAttribute("aria-activedescendant");
      showStatus(state, "No matching people.");
      return;
    }

    const fragment = document.createDocumentFragment();
    state.suggestions.forEach((suggestion, index) => {
      const option = document.createElement("button");
      option.type = "button";
      option.id = `mb-mention-option-${index}`;
      option.className = "mb-composer__mention-option";
      option.dataset.mbMentionOption = String(index);
      option.setAttribute("role", "option");
      option.setAttribute("aria-selected", index === state.activeIndex ? "true" : "false");

      const icon = document.createElement("span");
      icon.className = "mb-composer__mention-icon";
      icon.setAttribute("aria-hidden", "true");
      icon.textContent = suggestion.kind === "channel" ? "@" : initials(suggestion.name);

      const identity = document.createElement("span");
      identity.className = "mb-composer__mention-identity";

      const name = document.createElement("span");
      name.className = "mb-composer__mention-name";
      name.textContent = suggestion.name || suggestion.handle;

      const handle = document.createElement("span");
      handle.className = "mb-composer__mention-handle";
      handle.textContent = `@${suggestion.handle}`;

      identity.append(name, handle);
      option.append(icon, identity);
      fragment.append(option);
    });

    state.menu.replaceChildren(fragment);
    state.menu.hidden = false;
    state.open = true;
    state.loading = false;
    state.input.setAttribute("aria-expanded", "true");
    setActiveIndex(state, Math.max(state.activeIndex, 0));
  }

  function setActiveIndex(state, index) {
    if (state.suggestions.length === 0) {
      state.activeIndex = -1;
      state.input.removeAttribute("aria-activedescendant");
      return;
    }

    const wrapped = (index + state.suggestions.length) % state.suggestions.length;
    state.activeIndex = wrapped;
    const options = state.menu.querySelectorAll("[data-mb-mention-option]");
    options.forEach((option, optionIndex) => {
      const active = optionIndex === wrapped;
      option.classList.toggle("is-active", active);
      option.setAttribute("aria-selected", active ? "true" : "false");
      if (active) {
        state.input.setAttribute("aria-activedescendant", option.id);
        option.scrollIntoView({ block: "nearest" });
      }
    });
  }

  function fetchSuggestions(state, query) {
    if (!state.url) return;

    if (state.controller) state.controller.abort();
    state.controller = new AbortController();
    const requestId = ++state.requestId;
    state.timer = null;
    const url = new URL(state.url, window.location.origin);
    url.searchParams.set("q", query);
    state.loading = true;

    fetch(url.toString(), {
      headers: { Accept: "application/json" },
      credentials: "same-origin",
      signal: state.controller.signal
    })
      .then((response) => {
        if (!response.ok) throw new Error(`Mention search failed (${response.status})`);
        return response.json();
      })
      .then((data) => {
        if (!current || current !== state || state.requestId !== requestId) return;
        state.suggestions = Array.isArray(data.suggestions) ? data.suggestions : [];
        state.activeIndex = state.suggestions.length > 0 ? 0 : -1;
        renderSuggestions(state);
      })
      .catch((error) => {
        if (error.name === "AbortError") return;
        if (!current || current !== state || state.requestId !== requestId) return;
        state.loading = false;
        state.suggestions = [];
        state.activeIndex = -1;
        showStatus(state, "Could not load mention suggestions.");
      });
  }

  function handleInput(input) {
    const state = stateFor(input);
    if (!state) return;

    cancelPending(state);

    const mention = mentionAtCaret(input);
    if (!mention) {
      hideMenu(state);
      return;
    }

    state.loading = true;
    state.suggestions = [];
    state.activeIndex = -1;
    showStatus(state, "Searching people…");

    state.timer = window.setTimeout(() => {
      if (!current || current.input !== input || !input.isConnected) return;
      state.timer = null;
      fetchSuggestions(state, mention.query);
    }, DEBOUNCE_MS);
  }

  function selectSuggestion(state, index) {
    const suggestion = state.suggestions[index];
    if (!suggestion) return;

    const input = state.input;
    const mention = mentionAtCaret(input);
    if (!mention) {
      hideMenu(state);
      return;
    }

    const insertion = `@${suggestion.handle} `;
    const before = input.value.slice(0, mention.start);
    const after = input.value.slice(mention.end);
    input.value = before + insertion + after;
    const caret = before.length + insertion.length;
    input.setSelectionRange(caret, caret);
    hideMenu(state);
    input.focus();
    input.dispatchEvent(new Event("input", { bubbles: true }));
  }

  function submitComposer(form) {
    if (typeof form.requestSubmit === "function") {
      form.requestSubmit();
    } else {
      form.submit();
    }
  }

  function handleKeydown(event) {
    const input = event.target;
    if (!(input instanceof HTMLTextAreaElement) || !input.matches(COMPOSER_SELECTOR)) return;
    if (event.isComposing || event.keyCode === 229) return;

    const state = stateFor(input);
    if (!state) return;

    if (state.open) {
      if (event.key === "Escape") {
        event.preventDefault();
        hideMenu(state);
        return;
      }

      if (event.key === "ArrowDown" || event.key === "ArrowUp") {
        if (state.suggestions.length > 0) {
          event.preventDefault();
          const delta = event.key === "ArrowDown" ? 1 : -1;
          setActiveIndex(state, state.activeIndex + delta);
          return;
        }
      }

      if ((event.key === "Enter" || event.key === "Tab") && !event.shiftKey &&
          state.suggestions.length > 0) {
        event.preventDefault();
        selectSuggestion(state, state.activeIndex >= 0 ? state.activeIndex : 0);
        return;
      }

      if (event.key === "Enter" && !event.shiftKey && state.loading) {
        event.preventDefault();
        return;
      }
    }

    if (event.key === "Enter") {
      event.preventDefault();
      hideMenu(state);
      submitComposer(state.form);
    }
  }

  function handleFocusIn(event) {
    const input = event.target;
    if (!(input instanceof HTMLTextAreaElement) || !input.matches(COMPOSER_SELECTOR)) return;

    const mention = mentionAtCaret(input);
    if (mention) handleInput(input);
  }

  function handleDocumentMousedown(event) {
    if (event.target instanceof Element && event.target.closest("[data-mb-mention-option]")) {
      event.preventDefault();
    }
  }

  function handleDocumentClick(event) {
    if (!current) return;
    const target = event.target;
    if (!(target instanceof Element)) return;

    const option = target.closest("[data-mb-mention-option]");
    if (option && current.menu.contains(option)) {
      selectSuggestion(current, Number(option.dataset.mbMentionOption));
      return;
    }

    if (!target.closest("form.mb-composer")) closeCurrent();
  }

  function handleFocusOut(event) {
    if (!current) return;
    const next = event.relatedTarget;
    if (next instanceof Node && current.form.contains(next)) return;

    window.setTimeout(() => {
      if (!current) return;
      const active = document.activeElement;
      if (active instanceof Node && current.menu.contains(active)) return;
      hideMenu(current);
    }, 0);
  }

  function currentMessageBoardUserId() {
    const element = document.querySelector("[data-mb-current-user-id]");
    return element ? element.dataset.mbCurrentUserId : null;
  }

  function enhanceMentionedMessage(message) {
    if (!(message instanceof Element) || !message.matches(MESSAGE_SELECTOR)) return;

    const userId = currentMessageBoardUserId();
    if (!userId) return;

    const mentionedIds = (message.dataset.mbMentionedUserIds || "")
      .split(",")
      .filter((id) => id.length > 0);
    if (!mentionedIds.includes(userId)) return;

    message.classList.add("mb-message--mention");
    const meta = message.querySelector(".mb-message__meta");
    if (!meta || meta.querySelector(".mb-message__mention")) return;

    const marker = document.createElement("span");
    marker.className = "mb-message__mention";
    marker.textContent = "Tagged you";
    meta.append(marker);
  }

  function enhanceMentionedMessages(root = document) {
    if (root instanceof Element && root.matches(MESSAGE_SELECTOR)) {
      enhanceMentionedMessage(root);
    }
    if (root.querySelectorAll) {
      root.querySelectorAll(MESSAGE_SELECTOR).forEach(enhanceMentionedMessage);
    }
  }

  function startMentionedMessageObserver() {
    if (!document.documentElement) return;

    const observer = new MutationObserver((mutations) => {
      mutations.forEach((mutation) => {
        mutation.addedNodes.forEach((node) => {
          if (node instanceof Element) enhanceMentionedMessages(node);
        });
      });
    });
    observer.observe(document.documentElement, { childList: true, subtree: true });
    enhanceMentionedMessages(document);
  }

  document.addEventListener("input", (event) => {
    const input = event.target;
    if (input instanceof HTMLTextAreaElement && input.matches(COMPOSER_SELECTOR)) {
      handleInput(input);
    }
  });
  document.addEventListener("keydown", handleKeydown);
  document.addEventListener("focusin", handleFocusIn);
  document.addEventListener("focusout", handleFocusOut);
  document.addEventListener("mousedown", handleDocumentMousedown);
  document.addEventListener("click", handleDocumentClick);
  document.addEventListener("turbo:before-cache", closeCurrent);
  document.addEventListener("turbo:load", () => enhanceMentionedMessages(document));

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", startMentionedMessageObserver);
  } else {
    startMentionedMessageObserver();
  }
})();
