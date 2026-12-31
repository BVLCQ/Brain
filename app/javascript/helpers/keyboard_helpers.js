// Where the keys are on (keyboard.md §4, E-21): never on a phone or a tablet, and never below 900 px, where the
// sidebar is a drawer; there Brain is mouse and touch only. Fizzy's isMobile, plus the shell's own breakpoint.
export function keyboardOff() {
  return /iPhone|iPad|Android/.test(navigator.userAgent) || window.matchMedia("(width < 56.25rem)").matches
}

export function isMac() {
  return /Mac|iPhone|iPad/.test(navigator.platform || navigator.userAgent)
}

// Whether the owner has the keys of one letter off (Configurações › Atalhos, WCAG 2.1.4). The <body> says it, so it changes with a
// refresh, under an open dialog too.
function letterKeysOff() {
  return document.body.dataset.letterKeys === "off"
}

// Whether a control's aria-keyshortcuts has a key that does something now: a dialog kept open may still say one that is off.
export function acts(shortcuts) {
  return !letterKeysOff() || shortcuts.split(/\s+/).some((shortcut) => shortcut.length > 1)
}

// The one door of the keys of one letter: off, no script of the page hears them, Brain's or an extension's, but where isTyping says he
// types. That counts a list, where no key of Brain's acts, though an extension's own listener would hear one. What the browser itself
// does with a key goes on.
export function silenceLetterKeys() {
  addEventListener("keydown", (event) => {
    if (letterKeysOff() && isCharacter(event) && !isTyping(event.target)) event.stopImmediatePropagation()
  }, true)
}

// A key that writes one character, with Shift or not. Space is not one: it presses what has the focus. With ⌘ or Ctrl it is a
// shortcut, but AltGr, which writes the signs of many layouts, says it is Ctrl and Alt.
function isCharacter(event) {
  const writes = !event.metaKey && (!event.ctrlKey || event.getModifierState?.("AltGraph"))
  return writes && event.key !== " " && [ ...event.key ?? "" ].length === 1
}

// The key as the owner reads it, from a control's aria-keyshortcuts: ⌘K on a Mac and Ctrl+K elsewhere for
// "Meta+K Control+K", Esc as a keyboard has it; any other key as it is written.
export function keyLabel(shortcuts) {
  const options = shortcuts.split(/\s+/)
  const shortcut = options.find((option) => option.startsWith(isMac() ? "Meta+" : "Control+")) || options[0]

  return shortcut.replace(/^Meta\+/, "⌘").replace(/^Control\+/, "Ctrl+").replace(/^Escape$/, "Esc")
}

// A held Enter presses once, as a held key does (keyboard.md §1). The browser repeats the press of a button for as long as the key is down, and
// each answer may leave the focus on another control. In a text of many lines it goes on breaking lines.
export function pressOnceWhileHeld() {
  addEventListener("keydown", (event) => {
    if (event.key !== "Enter" || !event.repeat || event.target.closest?.("textarea, [contenteditable]:not([contenteditable=false])")) return

    event.preventDefault()
    event.stopImmediatePropagation()
  }, true)
}

// A control's name as the cheat sheet lists it: its aria-label, or its [data-hotkey-label] text, or its own text.
export function controlLabel(element) {
  const label = element.getAttribute("aria-label") || element.querySelector("[data-hotkey-label]")?.textContent || element.textContent
  return label.replace(/\s+/g, " ").trim()
}

// The modal dialog open on the page, if any: while it is open, only its own controls take keys (keyboard.md §4). A gate's
// dialog opens over the form that asked for it (#gate comes after the form in the layout), so the last one open is the
// one on top, which takes the keys.
export function openModal() {
  return [ ...document.querySelectorAll("dialog:modal") ].at(-1) || null
}

// Whether the sidebar is open as a drawer over the page: its checkbox is checked and the window is below the shell's
// own breakpoint. Past 900 px the sidebar sits beside the page and a checkbox left checked (the window grew after the
// menu was opened) overlays nothing, so it must not take an Esc.
export function shellMenuOverlays(checkbox) {
  return checkbox.checked && window.matchMedia("(width < 56.25rem)").matches
}

// The activity drawer while it is open: it lies over the page, whatever its width.
export function openActivity() {
  return document.querySelector("#activity-toggle:checked")?.closest("#activity") ?? null
}

// Whether a drawer is open (the activity drawer, a panel from the bottom held by its checkbox, or the sidebar below
// 900 px): Esc closes it, and only that (keyboard.md §1: "close the dialog, menu or drawer; otherwise go back").
export function openDrawer() {
  return [ ...document.querySelectorAll(".drawer-toggle:checked, .modal-toggle:checked") ].some((checkbox) => checkbox.id !== "shell-menu" || shellMenuOverlays(checkbox))
}

// Whether a key goes to a field the owner is typing in. A field of a closed dialog is not one: closing a dialog the
// owner opened by its key (⌘K from the page) leaves the focus in its field until the browser moves it (daisyUI's modal
// hides with visibility and a fade, not display: none), and a key pressed in that moment must press its control. A checkbox and a radio take
// no letter: he picks an answer and presses the key of Responder.
export function isTyping(target) {
  const field = target instanceof Element && target.closest("input:not([type=checkbox], [type=radio]), textarea, select, [contenteditable]:not([contenteditable=false])")
  return !!field && !field.closest("dialog:not([open])") && field.checkVisibility()
}

// Whether the key is an Esc that the field he is in has no use for: a search with nothing typed. It goes on to the page, whose control that
// goes back takes it (keyboard.md §2).
export function leavesEmptySearch({ key, target }) {
  return key === "Escape" && target instanceof Element && target.matches("input[type=search]") && !target.value
}
