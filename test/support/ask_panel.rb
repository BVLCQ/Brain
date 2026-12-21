# The /ask panel in the browser (P5-05, P5-07b): opening it on a session, waiting for a load of its frame, and pressing
# keys, for the system tests that drive it at the desktop and at a phone's width.
module AskPanel
  private
    # ⌘K › Perguntar ao Brain…, then Sessões, then the session's own row: each step waits for its load, so a click never
    # lands on the panel it is leaving (the new conversation lists the same session among its recent ones). The block
    # runs on the loaded Sessões.
    def open_panel_on(conversation)
      press :control, "k"
      loading_the_panel { within("dialog#jump") { click_on "Perguntar ao Brain…" } }
      within("dialog#ask[open]") do
        loading_the_panel { click_on "Sessões" }
        yield if block_given?
        loading_the_panel { within("li#conversation_#{conversation.id}") { click_on conversation.title } }
      end
    end

    # ⌘K › Perguntar ao Brain… over the page under it, with the question typed in ⌘K carried into the box.
    def open_panel_with(question)
      press :control, "k"
      find("#jump-query").send_keys question
      within("dialog#jump") { click_on "Perguntar ao Brain: “#{question}”" }
      assert_selector "dialog#ask[open] input[name=question]"
    end

    # Runs the step that loads the panel's frame, then waits until the panel has handled that load: Turbo shows the new
    # content a repaint or two before `turbo:frame-load`, and the ask controller then moves the focus and scrolls, so a
    # step taken on the content alone races both (#338). The listener goes on after the controller's, so it runs after.
    def loading_the_panel
      page.execute_script(<<~JS)
        const panel = document.querySelector("dialog#ask")
        delete panel.dataset.loaded
        panel.addEventListener("turbo:frame-load", () => panel.dataset.loaded = "", { once: true })
      JS
      yield
      page.document.assert_selector "dialog#ask[data-loaded]", visible: :all
    end

    def press(*keys)
      keyboard = page.driver.browser.action
      if keys.first.is_a?(Symbol) && keys.size > 1
        keyboard.key_down(keys.first).send_keys(*keys.drop(1)).key_up(keys.first).perform
      else
        keyboard.send_keys(*keys).perform
      end
    end
end
