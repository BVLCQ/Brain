require "application_system_test_case"
require "support/phone_browser"
require "support/phone_pages"

# Every page of his phone's, measured in a browser at the widths phones have (P8-18): what a thumb presses is on the screen, 44 px or more
# each way, and there without a key or a hover. The pages come from the code (PhonePages).
class PhoneWidthsTest < ApplicationSystemTestCase
  include PhoneBrowser, PhonePages

  # What he presses, in the dialog that is open or else on the page. The box of a checkbox is its label's, and of a row pressed whole, the row's.
  # A link inside a sentence is a word of it, as WCAG 2.5.8 has it. Past the edge is not a fault in a strip that scrolls under a finger.
  MEASURE = <<~'JS'
    (() => {
      const seen = (it) => it.checkVisibility({ visibilityProperty: true })
      const box = (it) => (it.matches("input") && it.closest("label") || it.matches("[data-press-whole]") && it.closest(".b-press-whole") || it).getBoundingClientRect()
      const parents = (it) => { const all = []; for (let up = it.parentElement; up; up = up.parentElement) all.push(up); return all }
      const inASentence = (it) => {
        if (!getComputedStyle(it).display.startsWith("inline")) return false
        const copy = parents(it).find((up) => !getComputedStyle(up).display.startsWith("inline")).cloneNode(true)
        copy.querySelectorAll("a, button").forEach((control) => control.remove())
        return copy.textContent.split(/\s+/).filter((word) => /\p{L}/u.test(word)).length >= 3
      }
      const name = (it) => `${it.localName}.${[ ...it.classList ].slice(0, 4).join(".")} “${(it.getAttribute("aria-label") || it.textContent || it.name || "").trim().replace(/\s+/g, " ").slice(0, 30)}”`

      const scope = [ ...document.querySelectorAll("dialog[open]") ].at(-1) ?? document
      const controls = [ ...scope.querySelectorAll("a[href], button, input:not([type=hidden]), select, textarea, summary, [role=button], [role=tab]") ]
        .filter((it) => !it.disabled && seen(it) && it.getBoundingClientRect().width > 0)
      const faults = []
      // Not innerWidth, which on a phone grows with the page that is too wide.
      const screen = document.documentElement.clientWidth
      if (document.documentElement.scrollWidth > screen) {
        const widest = [ ...document.querySelectorAll("main *") ].filter((it) => seen(it) && it.getBoundingClientRect().right > screen + 1 && !parents(it).some((up) => getComputedStyle(up).overflowX !== "visible")).at(-1)
        faults.push(`the page is ${document.documentElement.scrollWidth} wide${widest ? `, by ${name(widest)}` : ""}`)
      }
      for (const it of controls) {
        const { width, height } = box(it), { left, right } = it.getBoundingClientRect()
        if ((width < 43.5 || height < 43.5) && !inASentence(it)) faults.push(`${name(it)} is ${Math.round(width)}×${Math.round(height)}`)
        if ((left < -1 || right > screen + 1) && !parents(it).some((up) => /auto|scroll/.test(getComputedStyle(up).overflowX))) faults.push(`${name(it)} is past the edge`)
        if ([ it, ...parents(it) ].some((up) => getComputedStyle(up).opacity === "0") && !it.matches(".drawer-toggle")) faults.push(`${name(it)} waits for a hover`)
      }
      if ([ ...document.querySelectorAll("kbd") ].some(seen)) faults.push("a key is drawn")
      // With letters twice as big a long word has no line of its own size. An address of e-mail is a name with no space, and may break.
      const texts = document.createTreeWalker(document.querySelector("main"), NodeFilter.SHOW_TEXT)
      for (let text; screen >= 360 && (text = texts.nextNode());) {
        if (!seen(text.parentElement)) continue
        for (const { 0: word, index } of text.data.matchAll(/(?<!@\S*)(?<!\p{L})\p{L}{2,14}(?!\p{L}|\S*@)/gu)) {
          const range = document.createRange()
          range.setStart(text, index)
          range.setEnd(text, index + word.length)
          if (new Set([ ...range.getClientRects() ].map(({ top }) => Math.round(top))).size > 1) faults.push(`“${word}” is cut in two in ${name(text.parentElement)}`)
        }
      }
      return faults
    })()
  JS

  # A page that changed its size draws it a frame later, the menu that goes back out of sight among it.
  STILL = <<~JS
    const done = arguments[arguments.length - 1], until = performance.now() + 5_000
    const moving = () => #{AxeAssertions::MOVING}
    const drawn = () => document.body.offsetWidth === document.documentElement.clientWidth
    const look = () => (moving() || !drawn()) && performance.now() < until ? requestAnimationFrame(look) : done()
    requestAnimationFrame(() => requestAnimationFrame(look))
  JS

  setup { reduce_motion }

  test "each page has every control on the screen, 44 px or more, at 360, 390 and 430 px in both themes" do
    pages = phone_pages
    let_this_phone_in
    faults = pages.flat_map do |address|
      at_the_phone address
      assert_equal address, URI(page.current_url).request_uri
      %i[ light dark ].flat_map do |scheme|
        emulate_color_scheme scheme
        WIDTHS.flat_map { |size| measured("#{address} at #{size.first}, #{scheme}") { screen(*size) } }
      end
    end
    assert_empty faults, faults.join("\n")
  end

  test "the menu, what opens in place, and a phone held sideways are as wide as a thumb too" do
    pages = phone_pages
    let_this_phone_in
    at_the_phone "/"
    screen(360, 780)
    faults = measured("the menu") { open_the_menu }

    faults += pages.flat_map do |address|
      at_the_phone address
      sideways = measured("#{address}, sideways") { screen(844, 390) } + measured("#{address}, sideways on a big phone") { screen(932, 430) }
      screen(360, 780)
      closed = evaluate_script("document.querySelectorAll('main details:not([open])').length")
      sideways + closed.times.flat_map do |index|
        measured("#{address}, opened") { execute_script("document.querySelectorAll('main details').forEach((it, place) => { it.open = place === #{index} })") }
      end
    end
    assert_empty faults.uniq, faults.uniq.join("\n")
  end

  test "with names that have no space, letters twice as big and an empty Brain, nothing leaves the screen" do
    pages = phone_pages
    long = "Encomendar#{"farinha" * 30}"
    [ Task, Goal, Project, Deliverable, Decision, Win, Artifact ].each { |model| model.update_all(title: long) }
    let_this_phone_in
    # Letters twice as big are what the phone's own setting does, and Safari's: the page has half the width.
    faults = pages.flat_map do |address|
      at_the_phone address
      measured("#{address}, long names") { screen(360, 780) } + measured("#{address}, big letters") { screen(180, 390) }
    end
    at_the_phone "/"
    screen(180, 390)
    faults += measured("the menu, big letters") { open_the_menu }

    [ Task, Decision, Win, Question, Proposal ].each { |model| model.connection.disable_referential_integrity { model.delete_all } }
    faults += %w[ / /tarefas /decisoes /conquistas /linha-do-tempo ].flat_map do |address|
      at_the_phone address
      measured("#{address}, empty") { screen(360, 780) }
    end
    assert_empty faults.uniq, faults.uniq.join("\n")
  end

  test "with the keyboard over a dialog, what ends it is still on the screen" do
    let_this_phone_in
    screen(390, 844)
    at_the_phone "/tarefas/nova"
    assert_equal "width=device-width,initial-scale=1,interactive-widget=resizes-content", evaluate_script("document.querySelector('meta[name=viewport]').content")

    # What Android's keyboard leaves of the page.
    screen(390, 420)
    find("dialog[open] input[type=text]", match: :first).click
    button = "document.querySelector('dialog[open] button[type=submit]').getBoundingClientRect()"
    assert_operator evaluate_script("#{button}.bottom"), :<=, 420
    assert_operator evaluate_script("#{button}.top"), :>=, 0
  end

  private
    def screen(width, height)
      @width = width
      super
    end

    def open_the_menu = find("label[for=shell-menu], [data-action*='shell-menu']", match: :first).click

    def measured(what)
      yield
      page.evaluate_async_script(STILL)
      assert_equal @width, evaluate_script("document.documentElement.clientWidth"), what
      evaluate_script(MEASURE).map { "#{what}: #{it}" }
    end
end
