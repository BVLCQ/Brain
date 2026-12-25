// An exported page's own script (Export::Page writes it inside the file): the sections as tabs, a search and a filter
// for each table, and the theme. Without it the page still shows everything. It holds no text of the owner's: it reads
// the data beside it, writes text as text, and asks the network for nothing.
(() => {
  const { tables } = JSON.parse(document.getElementById("export-data").textContent)
  const fold = (text) => text.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase()

  document.querySelectorAll("[data-table]").forEach((block, index) => {
    const { filter, rows } = tables[index]
    const lines = block.querySelectorAll("tbody tr")
    const texts = rows.map((cells) => fold(cells.join(" ")))
    const [ search, choice, count ] = [ "search", "choice", "count" ].map((name) => block.querySelector(`[data-${name}]`))

    const show = () => {
      const shown = rows.map((cells, row) => texts[row].includes(fold(search.value.trim())) && (!choice?.value || cells[filter] === choice.value))
      lines.forEach((line, row) => { line.hidden = !shown[row] })
      count.textContent = `${shown.filter(Boolean).length}/${rows.length}`
    }

    new Set(choice ? rows.map((cells) => cells[filter]) : []).forEach((value) => choice.add(new Option(value, value)))
    search.addEventListener("input", show)
    choice?.addEventListener("change", show)
    block.querySelector("[data-tools]").hidden = false
    show()
  })

  const list = document.querySelector("[role=tablist]")
  const tabs = [ ...list.querySelectorAll("[role=tab]") ]

  const open = (chosen) => tabs.forEach((tab) => {
    const selected = tab === chosen
    tab.setAttribute("aria-selected", selected)
    tab.tabIndex = selected ? 0 : -1
    tab.classList.toggle("tab-active", selected)
    document.getElementById(tab.getAttribute("aria-controls")).hidden = !selected
  })

  tabs.forEach((tab, index) => {
    tab.addEventListener("click", () => open(tab))
    tab.addEventListener("keydown", ({ key }) => {
      const step = { ArrowRight: 1, ArrowLeft: -1 }[key]
      if (step) {
        const next = tabs.at((index + step) % tabs.length)
        open(next)
        next.focus()
      }
    })
  })
  list.hidden = false
  open(tabs[0])

  const theme = document.querySelector("[data-theme-switch]")
  theme.addEventListener("click", () => {
    const { dataset } = document.documentElement
    const dark = dataset.theme ? dataset.theme === "brain-dark" : matchMedia("(prefers-color-scheme: dark)").matches
    dataset.theme = dark ? "brain" : "brain-dark"
  })
  theme.hidden = false
})()
