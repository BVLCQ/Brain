export function isField(element) {
  return element instanceof HTMLInputElement || element instanceof HTMLTextAreaElement || element instanceof HTMLSelectElement
}

// Whether a field holds something other than what the page brought.
export function isChanged(field) {
  if (field instanceof HTMLSelectElement) return choseAnother(field)
  if (field.type === "checkbox" || field.type === "radio") return field.checked !== field.defaultChecked
  return field.value !== field.defaultValue
}

// Whether leaving the page would lose what he did on it: a token it shows once, a field he changed, or one whose words Brain refused, which
// it brought back to him. A search is nothing to save.
export function holdsUnsaved(page) {
  if (page.querySelector("[data-issued-token]")) return true

  return [ ...page.querySelectorAll("input:not([type=search]), textarea, select") ].some((field) => isChanged(field) || wasRefused(field))
}

function wasRefused(field) {
  return field.getAttribute("aria-invalid") === "true" && field.value !== ""
}

// With no option marked, a list of one choice opens at its first that can be chosen.
function choseAnother(select) {
  const options = [ ...select.options ]
  if (select.multiple) return options.some((option) => option.selected !== option.defaultSelected)

  const marked = options.filter((option) => option.defaultSelected).at(-1)
  return select.selectedOptions[0] !== (marked ?? options.find((option) => !option.matches(":disabled")))
}
