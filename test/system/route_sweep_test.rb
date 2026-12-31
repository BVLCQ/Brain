require "application_system_test_case"

# The route sweep (E-19, P2-15; testing.md §4): every page the app serves (RoutePages, read from the routes, Portfólio's
# with its extensions on), in both themes, reads as finished. Each shows no "undefined" or "NaN" and no empty chip, text
# that JavaScript writes included; has one h1; passes axe-core's WCAG 2.2 AA rules; and logs no console error.
module RouteSweep
  extend ActiveSupport::Concern

  # What a reader meets besides the text, as assert_no_broken_text reads it on the server's HTML.
  SHOWN = <<~JS
    (() => {
      const attributes = [...document.querySelectorAll("[title], [aria-label], [alt], [placeholder], [aria-valuenow], [aria-valuetext], progress, meter")]
        .flatMap((element) => ["title", "aria-label", "alt", "placeholder", "aria-valuenow", "aria-valuetext", "value"]
          .filter((name) => name !== "value" || element.matches("progress, meter")).map((name) => element.getAttribute(name)))
      return [document.body.innerText, document.title, ...attributes].filter(Boolean).join("\\n")
    })()
  JS

  # A visible heading that skips a level after the one before it (spec/04 §8: the headings stay in order).
  SKIPPED_HEADINGS = <<~JS
    (() => {
      let level = 0
      return [...document.querySelectorAll("h1, h2, h3, h4, h5, h6")].filter((heading) => heading.checkVisibility()).flatMap((heading) => {
        const skipped = Number(heading.tagName[1]) > level + 1 ? [`${heading.tagName} after h${level}: ${heading.textContent.trim().slice(0, 60)}`] : []
        level = Number(heading.tagName[1])
        return skipped
      })
    })()
  JS

  # An empty state (`data-empty`, the empty_state helper) whose next step (`data-next-step`) is missing or blank.
  MUTE_EMPTY_STATES = <<~JS
    [...document.querySelectorAll("[data-empty]")].filter((empty) => ![...empty.querySelectorAll("[data-next-step]")].some((step) => step.textContent.trim()))
      .map((empty) => empty.textContent.trim().slice(0, 120))
  JS

  # A control that the keys can be on without it showing (WCAG 2.4.7, and 1.4.11's 3:1): each is focused in turn, and the outline it or its
  # field draws is compared with what is behind it. A text field may go without, since its caret shows. A combobox would open its list.
  # Then the edge of every field at rest, at the same 3:1 (P-22), and the example an empty field shows, which axe does not read, at the 4.5:1 of any text (1.4.3).
  FAINT = <<~'JS'
    (() => {
      const pen = Object.assign(document.createElement("canvas"), { width: 1, height: 1 }).getContext("2d", { willReadFrequently: true })
      const rgba = (colour) => {
        pen.clearRect(0, 0, 1, 1)
        pen.fillStyle = colour
        pen.fillRect(0, 0, 1, 1)
        const [ r, g, b, a ] = pen.getImageData(0, 0, 1, 1).data
        return [ r, g, b, a / 255 ]
      }
      const over = (top, under) => [ 0, 1, 2 ].map((i) => top[i] * top[3] + under[i] * (1 - top[3])).concat(1)
      const light = (colour) => {
        const [ r, g, b ] = colour.map((it) => (it /= 255) <= 0.04045 ? it / 12.92 : ((it + 0.055) / 1.055) ** 2.4)
        return 0.2126 * r + 0.7152 * g + 0.0722 * b
      }
      const contrast = (one, other) => {
        const [ high, low ] = [ light(one), light(other) ].sort((a, b) => b - a)
        return (high + 0.05) / (low + 0.05)
      }
      const behind = (element) => {
        const fills = []
        for (let it = element; it && fills.at(-1)?.[3] !== 1; it = it.parentElement) fills.push(rgba(getComputedStyle(it).backgroundColor))
        return fills.reverse().reduce((under, top) => over(top, under), [ 255, 255, 255, 1 ])
      }
      const outline = (element) => {
        const { outlineStyle, outlineWidth, outlineColor, outlineOffset } = getComputedStyle(element)
        if (outlineStyle === "none" || parseFloat(outlineWidth) < 1) return 1
        const ground = behind(parseFloat(outlineOffset) < 0 ? element : element.parentElement)
        return contrast(over(rgba(outlineColor), ground), ground)
      }

      // The sides where a box around ends before the outline does. What scrolls ends where its content does, and boxes farther out cut nothing
      // that he can scroll to.
      const cut = (element) => {
        const { outlineWidth, outlineOffset } = getComputedStyle(element), out = parseFloat(outlineWidth) + parseFloat(outlineOffset)
        const at = element.getBoundingClientRect(), sides = new Set(), reached = {}
        for (let it = element.parentElement; it && !it.matches("dialog, body"); it = it.parentElement) {
          const box = it.getBoundingClientRect(), style = getComputedStyle(it)
          for (const [ axis, start, end, size, border ] of [ [ "X", "left", "right", "Width", "Left" ], [ "Y", "top", "bottom", "Height", "Top" ] ]) {
            const overflow = style[`overflow${axis}`], scrolls = /auto|scroll/.test(overflow)
            if (overflow === "visible" || reached[axis]) continue

            const from = box[start] + it[`client${border}`] - (scrolls ? it[`scroll${border}`] : 0)
            if (at[start] - out < from - 0.5) sides.add(start)
            if (at[end] + out > from + it[`${scrolls ? "scroll" : "client"}${size}`] + 0.5) sides.add(end)
            reached[axis] = scrolls && it[`scroll${size}`] > it[`client${size}`]
          }
          if (style.position === "fixed") break
        }
        return [ ...sides ]
      }

      // An outline that is still changing has the colour it started from.
      const still = new CSSStyleSheet()
      still.replaceSync("* { transition: none !important }")
      document.adoptedStyleSheets.push(still)

      const scope = document.querySelector("dialog[open]") ?? (location.pathname === "/" ? document.body : document.querySelector("main"))
      const controls = [ ...scope.querySelectorAll("a[href], button, summary, select, input:is([type=checkbox], [type=radio], [type=file], [type=submit]), [tabindex='0']") ]
      const faint = [ ...new Set(controls.filter((it) => it.checkVisibility({ visibilityProperty: true }) && !it.disabled && !it.matches("[role=combobox]")).flatMap((it) => {
        it.focus({ preventScroll: true, focusVisible: true })
        if (document.activeElement !== it) return []
        if (!it.matches(":focus-visible")) return [ `no focus to measure: ${it.outerHTML.slice(0, 120)}` ]

        const drawn = [ it, it.closest(".collapse"), it.closest(".input") ].filter(Boolean).toSorted((one, other) => outline(other) - outline(one))[0]
        const best = outline(drawn), sides = cut(drawn), html = it.outerHTML.replace(/\s+/g, " ").slice(0, 120)
        return [ ...(best < 3 ? [ `focus ${best.toFixed(2)}:1 ${html}` ] : []), ...(sides.length ? [ `outline cut ${sides.join(" ")} ${html}` ] : []) ]
      })) ]
      document.activeElement.blur()

      // The edge of each field at rest, or its fill where that is what shows it (a marked box), against what is around it.
      const fields = [ ...scope.querySelectorAll("input:not([type=hidden], [type=submit], [type=button], .btn), select, textarea") ].filter((it) => it.checkVisibility({ visibilityProperty: true, opacityProperty: true }) && !it.disabled)
      const pale = [ ...new Set(fields.map((it) => it.closest(".input, .select, .textarea, .file-input, form[data-question-composer]") ?? it)) ].filter((it) => !it.matches(".input-ghost, .sr-only")).flatMap((it) => {
        const ground = behind(it.parentElement), fill = behind(it), { borderTopStyle, borderTopWidth, borderTopColor } = getComputedStyle(it)
        const edge = borderTopStyle === "none" || parseFloat(borderTopWidth) < 1 ? 1 : contrast(over(rgba(borderTopColor), fill), ground)
        const best = Math.max(edge, contrast(fill, ground))
        return best < 3 ? [ `field ${best.toFixed(2)}:1 ${it.outerHTML.replace(/\s+/g, " ").slice(0, 160)}` ] : []
      })
      document.adoptedStyleSheets = document.adoptedStyleSheets.filter((it) => it !== still)

      const examples = [ ...scope.querySelectorAll("input[placeholder], textarea[placeholder]") ].filter((it) => it.placeholder && it.checkVisibility({ visibilityProperty: true }) && !it.disabled).flatMap((it) => {
        const { color, opacity } = getComputedStyle(it, "::placeholder"), ground = behind(it), [ r, g, b, a ] = rgba(color)
        const ratio = contrast(over([ r, g, b, a * opacity ], ground), ground)
        return ratio < 4.5 ? [ `example ${ratio.toFixed(2)}:1 ${it.placeholder.slice(0, 60)}` ] : []
      })
      return [ ...faint, ...pale, ...examples ]
    })()
  JS

  # A chip (a badge or a code) a person can see that says nothing, in its text or its name.
  EMPTY_CHIPS = <<~JS
    [...document.querySelectorAll(".badge, .b-code")].filter((chip) => chip.checkVisibility() &&
      !chip.textContent.trim() && !chip.getAttribute("aria-label") && !chip.getAttribute("title") && !chip.closest("[aria-hidden=true]"))
      .map((chip) => chip.outerHTML.slice(0, 120))
  JS

  included do
    include TaskTestHelper

    setup do
      acting_as(:owner) do
        extensions(:focus).turn_on
        extensions(:processes).turn_on
        extensions(:opportunities).turn_on
        extensions(:opportunity_drive).turn_on
        extensions(:reports).turn_on
        Extension.turn_on("brain2_import")
      end
      reduce_motion
      visit dev_session_path
      assert_selector "h1"
      console_errors
    end
  end

  private
    # The pages, and what only some records bring: a long form over its page, and a proposal with a field to answer in.
    def demo_pages
      proposal = acting_as(:agent) { Proposal.propose(kind: "fechar-acao", target: "TASK-0904", summary: "Feito", prov: "observado", source: "SRC-0001") }
      RoutePages.all + [ new_task_path, reviews_path(item: proposal.code) ]
    end

    def assert_pages_finished(pages, scheme)
      emulate_color_scheme(scheme)
      visit root_path
      assert_equal scheme.to_s == "dark", page.evaluate_script("matchMedia('(prefers-color-scheme: dark)').matches"), "the #{scheme} theme is on"
      console_errors
      findings = pages.index_with { findings_on(it) }.reject { |_, found| found.empty? }

      assert_empty findings, findings.map { |path, found| "#{path} (#{scheme}):\n  #{found.join("\n  ")}" }.join("\n")
    end

    # Everything wrong with the page at `path`, in words; nothing when it reads as finished.
    def findings_on(path)
      visit path
      assert_selector "main h1", visible: true
      assert_page_settled

      h1s = all("h1", visible: :all).size
      [ ("#{h1s} h1" unless h1s == 1),
        *lost_values.map { "shows #{it}" },
        *empty_chips.map { "an empty chip: #{it}" },
        *page.evaluate_script(SKIPPED_HEADINGS).map { "a heading out of order: #{it}" },
        *axe_violations,
        *page.evaluate_script(FAINT).map { "too faint: #{it}" },
        *console_errors.map { "console: #{it}" },
        *mute_empty_states.map { "an empty state that teaches no next step: #{it}" } ].compact
    end

    def lost_values
      page.evaluate_script(SHOWN).scan(ActionDispatch::IntegrationTest::LOST_VALUE)
    end

    def empty_chips
      page.evaluate_script(EMPTY_CHIPS)
    end

    def mute_empty_states
      page.evaluate_script(MUTE_EMPTY_STATES)
    end

    # The browser's console errors since the last call (Chrome's log, `goog:loggingPrefs`): what the page's scripts
    # logged or threw, and a resource or a policy the browser refused.
    def console_errors
      page.driver.browser.logs.get(:browser).select { it.level == "SEVERE" }.map(&:message)
    end
end

class RouteSweepTest < ApplicationSystemTestCase
  include RouteSweep

  %w[ light dark ].each do |scheme|
    test "renders every page of the demo finished in the #{scheme} theme" do
      pages = demo_pages
      assert_operator pages.size, :>=, 40, "the sweep found too few pages to be the whole app"

      assert_pages_finished pages, scheme
    end
  end

  test "catches what it sweeps for" do
    visit root_path
    assert_selector "main h1"
    console_errors

    page.execute_script(<<~JS)
      document.querySelector("main").insertAdjacentHTML("beforeend",
        '<button style="outline: none">Sem contorno</button><button style="outline-color: Canvas">Branco no branco</button>' +
        '<div style="overflow: hidden; width: 120px"><button style="width: 120px">Contorno cortado</button></div>' +
        '<label>Campo <input placeholder="Quase nada" class="input"></label><textarea aria-label="Quase sem borda" style="background: Canvas; border: 1px solid Canvas"></textarea>' +
        '<h1>Outro</h1><h4>Pulo</h4><p>há NaNd</p><span class="badge"></span><p data-empty>Nada aqui. <span data-next-step> </span></p><img src="data:,">')
      document.querySelector("main").setAttribute("aria-label", "undefined")
      const pale = new CSSStyleSheet()
      pale.replaceSync("::placeholder { opacity: 0.5 !important }")
      document.adoptedStyleSheets.push(pale)
      console.error("a probe's error")
    JS

    assert_equal 2, all("h1", visible: :all).size
    assert_equal [ "NaN", "undefined" ], lost_values.sort
    assert_equal 1, empty_chips.size
    assert_equal [ "Nada aqui." ], mute_empty_states
    assert_equal [ "H4 after h1: Pulo" ], page.evaluate_script(SKIPPED_HEADINGS)
    assert_equal [ "Sem contorno", "Branco no branco" ], page.evaluate_script(FAINT).grep(/\Afocus/).map { it[/>(.+?)</, 1] }
    assert_equal [ "Contorno cortado" ], page.evaluate_script(FAINT).grep(/\Aoutline cut left right top bottom/).map { it[/>(.+?)</, 1] }
    assert_includes page.evaluate_script(FAINT).grep(/\Aexample/).map { it[/:1 (.+)/, 1] }, "Quase nada"
    assert_equal [ "Quase sem borda" ], page.evaluate_script(FAINT).grep(/\Afield/).map { it[/aria-label="(.+?)"/, 1] }
    assert axe_violations.any? { it.start_with?("image-alt ") }, "axe-core finds the image with no alt"
    assert_match "a probe's error", console_errors.join
    assert_empty console_errors, "the log is read once"
  end
end

# The same sweep on a fresh install (spec/08 §4): no person, task, plan, document or portfolio yet, the owner's record
# included, so every page that needs no record shows its empty states. Each of them teaches the next step (E-19).
class FreshInstallRouteSweepTest < ApplicationSystemTestCase
  include RouteSweep

  setup :empty_the_database

  %w[ light dark ].each do |scheme|
    test "renders every page of a fresh install finished in the #{scheme} theme" do
      assert_pages_finished RoutePages.all(records: false), scheme
    end
  end

  private
    # Every row but the extensions' (an install has its official ones) and the events, which never go (ADR-0001); the
    # test's transaction puts them all back.
    def empty_the_database
      connection = ActiveRecord::Base.connection
      connection.execute("PRAGMA defer_foreign_keys = ON")
      (connection.tables - %w[ schema_migrations ar_internal_metadata events extensions ]).each do |table|
        connection.delete("DELETE FROM #{connection.quote_table_name(table)}")
      end
    end
end

# On a phone (E-21, 390×844), the demo's pages in the light theme: the layout changes below 900 px, the sidebar goes
# off-canvas and targets must still be 24 px.
class RouteSweepMobileTest < MobileSystemTestCase
  include RouteSweep

  test "renders every page of the demo finished on a phone" do
    assert_pages_finished demo_pages, :light
  end

  private
    # A computer's window at 400% is 320 px wide (WCAG 1.4.10): only a board or a table scrolls sideways, in its own strip.
    def findings_on(path)
      super.tap do |found|
        width = at_320_px { page.evaluate_script("document.documentElement.scrollWidth") }
        found << "#{width} px wide on a screen of 320" if width > 320
      end
    end

    # Not `at_phone_widths`, which asks the page for the width first: one that is too wide widens its own window.
    def at_320_px
      screen = ->(width, height) { page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width:, height:, deviceScaleFactor: 1, mobile: true) }
      screen.call(320, 640)
      yield
    ensure
      screen.call(*self.class::MOBILE)
    end
end
