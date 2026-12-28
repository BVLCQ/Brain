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
      pages = RoutePages.all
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
        '<h1>Outro</h1><h4>Pulo</h4><p>há NaNd</p><span class="badge"></span><p data-empty>Nada aqui. <span data-next-step> </span></p><img src="data:,">')
      document.querySelector("main").setAttribute("aria-label", "undefined")
      console.error("a probe's error")
    JS

    assert_equal 2, all("h1", visible: :all).size
    assert_equal [ "NaN", "undefined" ], lost_values.sort
    assert_equal 1, empty_chips.size
    assert_equal [ "Nada aqui." ], mute_empty_states
    assert_equal [ "H4 after h1: Pulo" ], page.evaluate_script(SKIPPED_HEADINGS)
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
    assert_pages_finished RoutePages.all, :light
  end
end
