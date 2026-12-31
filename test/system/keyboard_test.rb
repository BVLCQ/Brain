require "application_system_test_case"

# Mouse-first, keyboard-complete (E-01, E-02, E-03, U10): the five tests of docs/design/keyboard.md §5, on every page
# the shell serves, at the desktop viewport. A key presses a visible control (hotkey), Shift shows the keys without
# moving anything (keycaps), and `?` lists exactly the page's keys (cheatsheet).
class KeyboardTest < ApplicationSystemTestCase
  ALLOWLIST = Rails.root.join("test/system/keyboard_allowlist.yml")

  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
    focus_page
  end

  # 1. Every key has a visible control, and presses that one (test 3's "key equals click", for every key there is: past the
  # click, the two are the same event).
  test "gives every key a visible, enabled control of its own on every page" do
    pages.each do |path|
      visit path
      focus_page
      controls = keyed_controls

      # A step of the setup has its own frame: Sair and `?` at least, with Voltar or Continuar.
      assert_operator controls.size, :>=, least_keys(path), path
      controls.each do |control|
        assert control["visible"], "#{path}: the control of #{control["keys"]} (#{control["name"]}) is not visible"
        assert_not control["disabled"], "#{path}: the control of #{control["keys"]} (#{control["name"]}) is disabled"
      end

      shortcuts = controls.flat_map { it["keys"].split }
      assert_equal shortcuts.uniq, shortcuts, "#{path}: two controls share a key"
      assert_empty keys_that_miss, "#{path}: a key that does not press its own control"
    end
  end

  # 2. Every action has a key.
  test "gives every command control a key, or a reason in the allowlist" do
    allowlist = YAML.load_file(ALLOWLIST)
    assert_kind_of Hash, allowlist
    allowlist.each { |command, reason| assert reason.to_s.strip.present?, "#{command} is allowlisted with no reason" }
    Source.create!(kind: "slack", key: "slack-da-padaria", window: "2d") # stopped, so Fontes has every control it can

    pages.each do |path|
      visit path
      focus_page
      assert_empty unkeyed_commands(allowlist), "#{path}: command controls with no key and no allowlist entry"
    end

    page.execute_script(<<~JS)
      document.querySelector("main").insertAdjacentHTML("beforeend",
        '<button type="button" data-command="probe-unkeyed">x</button><button type="button" data-command="probe-allowed">y</button>')
    JS
    assert_equal [ "probe-unkeyed" ], unkeyed_commands(allowlist.merge("probe-allowed" => "a reason"))
  end

  # Configurações › Backup has other controls once a copy is there, and more once its folder's form is open.
  test "gives Backup's controls their keys with a copy on the page and the form open" do
    with_two_backups do |shown|
      visit settings_backup_path
      focus_page
      assert_selector "[data-backup-copy]", count: 2
      assert_empty unkeyed_commands(YAML.load_file(ALLOWLIST))
      assert_equal keyed_controls.size, keyed_controls.count { it["visible"] }

      press "o"
      assert_field "backup[folder]"
      assert_empty unkeyed_commands(YAML.load_file(ALLOWLIST))
      shortcuts = keyed_controls.flat_map { it["keys"].split }
      assert_equal shortcuts.uniq, shortcuts
      assert_equal keyed_controls.size, keyed_controls.count { it["visible"] }

      focus_page
      press "s"
      assert_selector "#toasts", text: I18n.t("configurations.backup.update.done")
      newest, older = all("[data-backup-copy]").map { it["data-backup-copy"] }
      folder = Backup::Folder.current.to_s
      # `p` is "Mostrar na pasta" of the copy the keys are on: a Mac's Finder selects it, Linux opens its folder.
      { "apple_silicon" => [ "open", "-R", File.join(folder, newest) ], "linux" => [ "xdg-open", folder ] }.each do |kind, command|
        shown.clear
        on_platform(kind) do
          visit settings_backup_path
          focus_page
          press "p"
          assert_selector "#toasts", text: I18n.t("backups.reveal.shown")
        end
        assert_equal [ command ], shown, kind
      end

      page.execute_script("document.querySelector('[data-command=backup-reveal]').focus()")
      press "j"
      assert_selector "[data-backup-copy='#{older}'][data-selected] [aria-keyshortcuts=p]"
      assert_selector "[data-command=backup-reveal][aria-keyshortcuts]", count: 1
      assert_empty unkeyed_commands(YAML.load_file(ALLOWLIST))

      # `r` is Restaurar… of the copy the keys are on, and `v` Voltar of the kept Brain they are on: each opens its gate.
      press "r"
      assert_selector "dialog#gate-dialog[open] [data-gate-preview]", text: older
      page.current_window.resize_to(390, 844)
      begin
        assert_match(/local/, page.evaluate_script("getComputedStyle(document.querySelector('[data-gate-preview]')).backgroundAttachment"), "a box that scrolls shades the edge with more to read")
        assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, page.evaluate_script("document.documentElement.clientWidth"), "nothing runs over a phone's width"
      ensure
        page.current_window.resize_to(*self.class::DESKTOP)
      end
      press :escape
      assert_no_selector "dialog#gate-dialog"
      # A closed gate sends the page to itself: the keys wait for the page that comes back.
      assert_page_settled
      focus_page
      press "v"
      assert_selector "dialog#gate-dialog[open]", text: "Voltar para o Brain anterior"
      press :escape
      assert_no_selector "dialog#gate-dialog"
      # The same: a focus set on the page that is leaving is lost when the next one renders, and the key goes nowhere
      # (main's own run of 622d558c).
      assert_page_settled
      focus_page
      page.execute_script("document.querySelector('[data-restore-kept] button').focus()")
      assert_selector "[data-restore-kept] button:focus"
      press "j"
      assert_selector "[data-restore-kept]:last-child[data-selected] [data-command=restore-back][aria-keyshortcuts=v]"
      assert_selector "[data-command=restore-back]", count: 2
      assert_selector "[data-command=restore-let-go][aria-keyshortcuts=x]", count: 1
      # `x` is Apagar de vez… of that same one: its gate says all before the field, at a phone's width too, and takes no `a`.
      press "x"
      assert_selector "dialog#gate-dialog[open][data-gate=typed_consent] [data-gate-act]", text: "Apagar de vez o Brain que estava aqui até"
      page.current_window.resize_to(390, 844)
      begin
        assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, page.evaluate_script("document.documentElement.clientWidth")
        above = "['[data-gate-act]', '[data-gate-warning]', \"[name='gate[typed]']\"].map((part) => document.querySelector(`dialog#gate-dialog ${part}`).getBoundingClientRect().top)"
        assert_equal page.evaluate_script(above).sort, page.evaluate_script(above)
      ensure
        page.current_window.resize_to(*self.class::DESKTOP)
      end
      press :escape
      assert_no_selector "dialog#gate-dialog"
    end
  end

  # Objetivos e projetos shows one of three ways at a time, and a way out of sight takes its keys with it (P8-04i).
  test "gives Objetivos e projetos the keys of the way he picked, by the mouse or by its key, and no other" do
    ways = { "Descrever" => [ "d", %w[ p ] ], "Subir um arquivo" => [ "s", %w[ p ] ], "Fazer à mão" => [ "f", %w[ c n ] ] }
    visit setup_step_path("planejamento")
    focus_page
    assert_way_keys []
    carried = page.evaluate_script("[...document.querySelectorAll('#setup-plan [data-row-key]')].map((control) => control.dataset.rowKey)")
    assert_equal ways.values.flat_map(&:last).uniq.sort, carried.sort, "a way shows every key a hidden control carries"

    ways.each_value do |key, keys|
      press key
      assert_way_keys keys
    end
    ways.each do |title, (_, keys)|
      choose title
      focus_page
      assert_way_keys keys
    end
    press "n"
    assert_selector "[data-line=goals]", count: 2
    focus_page
    press "?"
    assert_equal ways.map { |title, (key, _)| "#{key} #{title}" }, cheatsheet_rows.filter_map { |key, text| text.squish if key.in?(%w[ d s f ]) }
    send_keys :escape
  end

  # 3. Key equals click, one sample per family: an area (a number key), the activity drawer (`), the jump menu (⌘K)
  # and the cheat sheet (?).
  test "makes each key do what clicking its control does" do
    visit "/atividade"
    focus_page
    press "1"
    assert_selector "h1", text: "Início"
    by_key = [ current_path, find("nav a[aria-current=page]").text ]

    visit "/atividade"
    click_link "Início"
    assert_selector "h1", text: "Início"
    assert_equal by_key, [ current_path, find("nav a[aria-current=page]").text ]

    { "`" => -> { click_button "Atividade" } }.each do |key, click|
      press key
      by_key = activity_state
      close_activity

      click.call
      assert_equal by_key, activity_state
      assert_equal [ true, "true" ], by_key
      close_activity
    end

    open_jump
    by_key = dialog_state("jump")
    send_keys :escape
    click_button "Ir para…"
    assert_equal by_key, dialog_state("jump")
    assert_equal [ true, "jump-query" ], by_key
    send_keys :escape

    press "?"
    by_key = cheatsheet_rows
    send_keys :escape
    click_button "Atalhos desta página"
    assert_equal by_key, cheatsheet_rows
    assert_not_empty by_key
  end

  # 4. Shift reveals and does not shift.
  test "shows every control's key while Shift is held, and moves nothing" do
    before = boxes
    controls = keyed_controls

    keyboard.key_down(:shift).perform
    assert_selector ".b-keycap", count: controls.size
    assert_equal boxes, before, "holding Shift moved the layout"
    assert_empty keycaps_away_from_their_corner, "every keycap sits on its control's top right corner"
    assert_equal Nav.entries.filter_map(&:number).sort, all(".b-keycap").map(&:text).grep(/\A\d\z/).sort
    assert_includes all(".b-keycap").map(&:text), "?"

    keyboard.key_up(:shift).perform
    assert_no_selector ".b-keycap"
    assert_equal boxes, before

    keyboard.key_down(:shift).perform
    assert_selector ".b-keycap", count: controls.size
    page.execute_script("window.dispatchEvent(new Event('blur'))")
    assert_no_selector ".b-keycap"
    keyboard.key_up(:shift).perform
  end

  # 5. The cheat sheet equals the controls.
  test "lists in the cheat sheet exactly the keys of the page's controls" do
    pages.each do |path|
      visit path
      focus_page
      shortcuts = keyed_controls.map { it["keys"] }.sort
      own = page.evaluate_script(%([...document.querySelectorAll("[aria-keyshortcuts]")].filter((e) => !e.closest("dialog, [data-hotkeys=global]")).length))
      title = find("main h1").text

      press "?"
      assert_equal shortcuts, cheatsheet_rows.map(&:first).sort, path
      within "dialog#cheatsheet" do
        assert_selector "h2", text: "Atalhos desta página"
        assert_selector "h3", text: /\Aglobais\z/i
        assert_selector "h3", text: /\A#{Regexp.escape(title)}\z/i
        within(:xpath, ".//section[h3[normalize-space()='Globais']]") do
          if RoutePages.shell?(path)
            assert_selector "li", text: /Ir para…/
            assert_selector "li", text: "Atividade"
            # Inside Configurações the areas are not on screen, and neither are their numbers (P-28).
            if Nav.settings_page?(path)
              assert_no_selector "li[data-keyshortcuts]", text: /\A\d/
              assert_selector "li[data-keyshortcuts=Escape]", text: /Voltar para/
            else
              assert_selector "li", text: "Início"
            end
          end
        end
        if own.zero?
          assert_text "Esta página não tem teclas próprias."
        else
          assert_no_text "Esta página não tem teclas próprias."
        end
      end
      send_keys :escape
      assert_no_selector "dialog#cheatsheet[open]"
    end
  end

  test "reads the cheat sheet from the page each time it opens" do
    page.execute_script(<<~JS)
      document.querySelector("main").insertAdjacentHTML("beforeend",
        '<button type="button" class="btn" aria-keyshortcuts="n">Nota rápida</button>')
    JS

    press "?"
    within "dialog#cheatsheet" do
      within(:xpath, ".//section[h3[normalize-space()='Início']]") do
        assert_selector "li[data-keyshortcuts=n]", text: "Nota rápida"
      end
      assert_no_text "Esta página não tem teclas próprias."
    end
  end

  test "keeps the keys off while the owner types, and behind an open dialog" do
    open_jump

    send_keys "1?`"
    assert_equal "1?`", find("#jump-query").value
    assert_equal "/", current_path
    assert_no_selector "dialog#cheatsheet[open]"

    send_keys :escape
    press "?"
    assert_selector "dialog#cheatsheet[open]"
    press "2"
    assert_equal "/", current_path, "a number key went through the open cheat sheet"
  end

  # Opened by ⌘K from the page, the jump menu has no control to hand the focus back to, so for a moment after Escape
  # the focus is still in its field, now hidden. A key the owner presses then is not typing: it presses its control.
  test "takes the keys back as soon as the jump menu closes, even while the focus is still in its field" do
    open_jump
    send_keys "1?`"

    page.execute_script(<<~JS)
      const field = document.getElementById("jump-query")
      document.getElementById("jump").close()
      field.dispatchEvent(new KeyboardEvent("keydown", { key: "?", bubbles: true, cancelable: true }))
    JS
    assert_selector "dialog#cheatsheet[open]"
  end

  test "opens a record by its code from the jump menu, legacy codes too" do
    Task.find_each(&:reindex)
    record_visits

    open_jump
    send_keys "a-901"
    within "dialog#jump" do
      assert_selector "[role=option][aria-selected=true][href='/tarefas/TASK-0901']", text: /TASK-0901.*Conferir o forno a lenha.*código exato/m
    end
    send_keys :enter

    # The task page is P2-06's; until it exists the visit ends on a 404, so the test reads the visit Turbo started.
    assert_equal [ "/tarefas/TASK-0901" ], visits
  end

  test "walks the jump menu's results with the arrows and opens the chosen one" do
    open_jump
    within "dialog#jump" do
      assert_selector "[role=option]", count: jump_results_size
      assert_selector "[role=option][aria-selected=true]", text: "Início"
    end

    send_keys :down, :down, :up, :down
    within("dialog#jump") { assert_selector "[role=option][aria-selected=true]", text: "Revisão" }
    assert_equal find("[role=option][aria-selected=true]")[:id], find("#jump-query")["aria-activedescendant"]

    send_keys "j"
    assert_equal "j", find("#jump-query").value, "j types in the field"

    visit "/atividade"
    focus_page
    open_jump
    send_keys "inic"
    within("dialog#jump") { assert_selector "[role=option][aria-selected=true]", text: /Início.*no título/m }
    send_keys :enter

    assert_selector "h1", text: "Início"
    assert_equal "/", current_path
  end

  test "opens the jump menu result the owner clicks" do
    visit "/atividade"
    click_button "Ir para…"
    within("dialog#jump") { click_on "Início" }

    assert_selector "h1", text: "Início"
    assert_equal "/", current_path
  end

  %w[light dark].each do |scheme|
    test "passes axe-core WCAG 2.2 AA with the jump menu and the cheat sheet open in the #{scheme} theme" do
      emulate_color_scheme(scheme)
      visit current_path
      focus_page

      open_jump
      within("dialog#jump") { assert_selector "[role=option]", count: jump_results_size }
      assert_no_axe_violations
      send_keys :escape

      press "?"
      within("dialog#cheatsheet") { assert_selector "li[data-keyshortcuts]" }
      assert_no_axe_violations
    end
  end

  private
    # Every page the app serves, read from the routes (RoutePages, #216), with the pages of the extensions the setup
    # turned on.
    def pages
      RoutePages.all
    end

    def keyboard
      page.driver.browser.action
    end

    # Two copies in a data folder of the test's own, and a file manager that only takes note.
    def with_two_backups
      machine, launcher, shown = Health::Checks.machine, Original::InFolder.launcher, []
      Health::Checks.machine, Original::InFolder.launcher = FakeHealthMachine.new, ->(command) { shown << command }
      [ 1.day.ago, Time.current ].each do |at|
        Backup::Work.new(folder: Backup::Folder.default.prepare, token: SecureRandom.hex(8), why: Backup::ASKED, clock: -> { at }).shelve
      end
      available, Backup::Restore.availability = Backup::Restore.availability, -> { true }
      %w[ kept-0123456789ab kept-0123456789cd ].each do |name|
        kept = Backup::Restore.directory.join(name).tap { it.join("storage").mkpath; it.join("files").mkpath }
        Backup::Source.open(ActiveRecord::Base.connection_db_config.database) { it.execute("VACUUM INTO ?", [ kept.join("storage", Backup::Restore::Preparation.primary).to_s ]) }
      end
      yield shown
    ensure
      Backup::Restore.availability = available if available
      Health::Checks.machine.remove
      Health::Checks.machine, Original::InFolder.launcher = machine, launcher
    end

    # Runs the block with the whole app on another machine: `Brain::Platform.as` reaches only the test's own thread, and the
    # page is served by the server's.
    def on_platform(kind)
      here = Brain::Platform.current
      Brain::Platform.instance_variable_set(:@current, Brain::Platform.new(kind))
      yield
    ensure
      Brain::Platform.instance_variable_set(:@current, here)
    end

    # What the jump menu lists with nothing typed: the screens, then Perguntar ao Brain (P5-05), then the extensions'
    # actions (P2-12).
    def jump_results_size
      Nav.entries.size + Brain::Extensions.slots(:jump_action).size + 1
    end

    # Keys go to the page the owner is in: a click on its title gives the window the focus, as a person's first click
    # does (a driven browser's window starts without it, and the dialogs could not focus their fields).
    def focus_page
      find("main h1").click
    end

    # A chord holds its modifier down while the key goes: press(:control, "k").
    def press(*keys)
      if keys.first.is_a?(Symbol) && keys.size > 1
        keyboard.key_down(keys.first).send_keys(*keys.drop(1)).key_up(keys.first).perform
      else
        keyboard.send_keys(*keys).perform
      end
    end

    def send_keys(*keys)
      press(*keys)
    end

    # ⌘K, then wait for the field to take the focus: keys sent before it has land on the page.
    def open_jump
      press :control, "k"
      assert_selector "#jump-query:focus"
    end

    # The keys every page has: Atividade, `?` and, in the shell, Ir para… with the numbers of the areas, or, inside Configurações, Esc alone.
    def least_keys(path)
      return 3 unless RoutePages.shell?(path)
      Nav.settings_page?(path) ? 4 : Nav.entries.count(&:number) + 3
    end

    def record_visits
      page.execute_script("window.visits = []; document.addEventListener('turbo:visit', (event) => window.visits.push(new URL(event.detail.url).pathname))")
    end

    def visits
      page.evaluate_script("window.visits")
    end

    # Each control with a key, outside the dialogs: its keys, its name, and whether a person can see and use it.
    def keyed_controls
      page.evaluate_script(<<~JS)
        [...document.querySelectorAll("[aria-keyshortcuts]")].filter((element) => !element.closest("dialog")).map((element) => ({
          keys: element.getAttribute("aria-keyshortcuts"),
          name: element.getAttribute("aria-label") || element.textContent.trim(),
          visible: element.checkVisibility({ checkOpacity: true, checkVisibilityCSS: true }),
          disabled: element.matches(":disabled, [aria-disabled=true]")
        }))
      JS
    end

    # Presses every key of the page, and catches each click before the page does: the keys whose click, or whose focus, did not
    # land on the control that says the key.
    def keys_that_miss
      page.evaluate_script(<<~JS)
        (() => {
          let landed = null
          const caught = (event) => {
            landed = event.target.closest("[aria-keyshortcuts]")
            event.preventDefault()
            event.stopImmediatePropagation()
          }
          const lands = (control, combo) => {
            const parts = combo.split("+")
            const key = parts.pop()
            landed = null
            document.activeElement?.blur()
            document.body.dispatchEvent(new KeyboardEvent("keydown", { key: parts.length ? key.toLowerCase() : key, shiftKey: key === "?",
              metaKey: parts.includes("Meta"), ctrlKey: parts.includes("Control"), bubbles: true, cancelable: true }))
            return landed === control || document.activeElement === control
          }

          window.addEventListener("click", caught, true)
          try {
            return [...document.querySelectorAll("[aria-keyshortcuts]")].filter((control) => !control.closest("dialog")).flatMap((control) =>
              control.getAttribute("aria-keyshortcuts").split(" ").filter((combo) => !lands(control, combo)))
          } finally {
            window.removeEventListener("click", caught, true)
            document.activeElement?.blur()
          }
        })()
      JS
    end

    # The page has these keys of the ways, on controls in sight, and the cheat sheet and Shift show what the controls have.
    def assert_way_keys(keys)
      ways = "#setup-plan [data-row-key][aria-keyshortcuts]"
      assert_selector ways, count: keys.size
      assert_equal keys, all(ways).map { it["aria-keyshortcuts"] }.sort
      controls = keyed_controls
      assert_empty controls.reject { it["visible"] }
      shortcuts = controls.map { it["keys"] }.sort
      assert_equal shortcuts.uniq, shortcuts
      assert_empty unkeyed_commands(YAML.load_file(ALLOWLIST))

      keyboard.key_down(:shift).perform
      begin
        # A control past the window's foot has its cap past it too.
        assert_selector ".b-keycap", count: controls.size, visible: :all
        assert_empty keycaps_away_from_their_corner
      ensure
        keyboard.key_up(:shift).perform
      end
      assert_no_selector ".b-keycap", visible: :all
      press "?"
      assert_equal shortcuts, cheatsheet_rows.map(&:first).sort
      send_keys :escape
      assert_no_selector "dialog#cheatsheet[open]"
    end

    # A control that carries a key of its row, its fold or its part (card_keys) has it while the row is selected, the fold
    # open or the part in sight: it counts as keyed in a closed fold or a hidden part, and in a row while another row's same
    # control holds the key.
    def unkeyed_commands(allowlist)
      page.evaluate_script(<<~JS).reject { allowlist.key?(it) }
        [...document.querySelectorAll("[data-command]:not([aria-keyshortcuts])")].filter((element) => {
          const held = document.querySelector(`[data-command="${element.dataset.command}"][aria-keyshortcuts="${element.dataset.rowKey}"]`)
          const hidden = element.closest("[data-controller~=card-keys]")?.checkVisibility() === false
          return !(element.dataset.rowKey && (element.closest("details:not([open])") || hidden || held))
        }).map((element) => element.dataset.command)
      JS
    end

    # The cheat sheet's rows, once it has filled them.
    def cheatsheet_rows
      assert_selector "dialog#cheatsheet li[data-keyshortcuts]", text: /\S/
      all("dialog#cheatsheet li[data-keyshortcuts]").map { [ it["data-keyshortcuts"], it.text ] }
    end

    def activity_state
      within("#activity") { assert_selector "h2", text: "Atividade", visible: true }
      [ page.evaluate_script("document.getElementById('activity-toggle').checked"),
        find("button[aria-controls=activity]")["aria-expanded"] ]
    end

    def close_activity
      within("#activity") { click_button "Fechar a atividade" }
      assert_no_selector "#activity h2", visible: true
    end

    def dialog_state(id)
      assert_selector "dialog##{id}[open]"
      page.evaluate_script("[document.getElementById('#{id}').matches(':modal'), document.activeElement.id]")
    end

    # The keycaps whose middle is not within a keycap's size of a keyed control's top right corner.
    def keycaps_away_from_their_corner
      page.evaluate_script(<<~JS)
        (() => {
          const corners = [...document.querySelectorAll("[aria-keyshortcuts]")].map((element) => element.getBoundingClientRect())
          return [...document.querySelectorAll(".b-keycap")].map((keycap) => keycap.getBoundingClientRect()).filter((box) => {
            const [x, y] = [box.x + box.width / 2, box.y + box.height / 2]
            return !corners.some((corner) => Math.abs(corner.right - x) <= box.width && Math.abs(corner.top - y) <= box.height)
          }).map((box) => [box.x, box.y])
        })()
      JS
    end

    # Where every control with a key, the sidebar and the page sit on the screen.
    def boxes
      page.evaluate_script(<<~JS)
        [...document.querySelectorAll("[aria-keyshortcuts], aside, main")].map((element) => {
          const box = element.getBoundingClientRect()
          return [box.x, box.y, box.width, box.height]
        })
      JS
    end
end

# Below 900 px Brain is mouse and touch only (E-21): no key presses anything and Shift shows nothing, while every
# control stays, the jump menu included.
class KeyboardMobileTest < MobileSystemTestCase
  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "turns the keys off and keeps the controls" do
    keyboard = page.driver.browser.action
    keyboard.send_keys("2").perform
    keyboard.send_keys("`").perform
    keyboard.key_down(:control).send_keys("k").key_up(:control).perform
    keyboard.key_down(:shift).perform

    assert_equal "/", current_path
    assert_no_selector ".b-keycap"
    assert_no_selector "dialog[open]"
    assert_no_selector "#activity h2", visible: true
    keyboard.key_up(:shift).perform

    assert_no_button "Atalhos desta página"
    click_button "Abrir o menu"
    within("aside") { click_button "Ir para…" }
    within("dialog#jump") { assert_selector "[role=option]", text: "Tarefas" }
  end
end

# The five tests again with the test-only extension on (P2-12): its page, one of its records, its goal tab and its
# settings panel join the sweep, its number key 8 is one more control, and its ⌘K action closes the jump menu's list.
class KeyboardWithExtensionTest < KeyboardTest
  include TestExtension

  setup do
    turn_on_test_extension
    visit "/"
    assert_selector "nav a[href='/fornadas'] [data-nav-number]", text: "8"
    focus_page
  end

  test "opens the extension's page with its number key" do
    press "8"

    assert_selector "h1", text: "Fornadas"
    assert_equal "/fornadas", current_path
  end
end

# The five tests again with Portfólio's extensions on (P2-13): its tabs, both record pages and a goal's Do Portfólio tab
# join the sweep, and its number key 5 opens it.
class KeyboardWithPortfolioTest < KeyboardTest
  include TaskTestHelper

  setup do
    acting_as(:owner) do
      extensions(:processes).turn_on
      extensions(:opportunities).turn_on
      extensions(:opportunity_drive).turn_on
      Extension.turn_on("brain2_import")
    end
    visit "/"
    assert_selector "nav a[href='/portfolio'] [data-nav-number]", text: "5"
    focus_page
  end

  test "opens Portfólio with its number key" do
    press "5"

    assert_selector "h1", text: "Portfólio"
    assert_equal "/portfolio", current_path
  end
end
