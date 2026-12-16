require "test_helper"

# hotkey_link_to and hotkey_button_to (keyboard.md §1, E-02): one declaration writes the key's binding and its
# aria-keyshortcuts on the control, beside the control's own data-controller and data-action.
class HotkeysHelperTest < ActionView::TestCase
  test "binds a letter or a digit to the link it presses" do
    link = parse(hotkey_link_to("Tarefas", "/tarefas", key: "2")).at_css("a")

    assert_equal "/tarefas", link["href"]
    assert_equal "Tarefas", link.text
    assert_equal "2", link["aria-keyshortcuts"]
    assert_equal "hotkey", link["data-controller"]
    assert_equal "keydown.2@document->hotkey#click", link["data-action"]
  end

  test "keeps the link's own options, controller and action, with a block" do
    html = hotkey_link_to("/", { class: "font-medium", aria: { current: "page" }, data: { controller: "tip", action: "tip#show" } }, key: "1") { "Início" }
    link = parse(html).at_css("a")

    assert_equal "font-medium", link["class"]
    assert_equal "page", link["aria-current"]
    assert_equal "1", link["aria-keyshortcuts"]
    assert_equal "tip hotkey", link["data-controller"]
    assert_equal "keydown.1@document->hotkey#click tip#show", link["data-action"]
    assert_equal "Início", link.text
  end

  test "binds the button of a form" do
    form = parse(hotkey_button_to("Concluir", "/tarefas/TASK-0901/closure", key: "d", class: "btn btn-sm"))

    assert_equal "/tarefas/TASK-0901/closure", form.at_css("form")["action"]
    button = form.at_css("button")
    assert_equal "btn btn-sm", button["class"]
    assert_equal "d", button["aria-keyshortcuts"]
    assert_equal "keydown.d@document->hotkey#click", button["data-action"]
  end

  test "binds ⌘K and Ctrl+K together, ? with or without Shift, and the backtick" do
    assert_equal({ data: { controller: "hotkey", action: "keydown.meta+k@document->hotkey#click keydown.ctrl+k@document->hotkey#click jump#open" },
      aria: { keyshortcuts: "Meta+K Control+K" } }, hotkey_options("mod+k", data: { action: "jump#open" }))
    assert_equal "keydown.shift+question@document->hotkey#click keydown.question@document->hotkey#click", hotkey_options("?")[:data][:action]
    assert_equal "?", hotkey_options("?")[:aria][:keyshortcuts]
    assert_equal({ controller: "hotkey", action: "keydown.backtick@document->hotkey#click" }, hotkey_options("`")[:data])
  end

  test "leaves a control with no key as it is" do
    link = parse(hotkey_link_to("Decisões", "/decisoes", key: nil)).at_css("a")

    assert_nil link["aria-keyshortcuts"]
    assert_nil link["data-controller"]
    assert_nil link["data-action"]
  end

  test "refuses a key it has no binding for" do
    [ "ctrl+j", "J", "dd", "", "enter", "\u2028" ].each do |key|
      assert_raises(ArgumentError, key.inspect) { hotkey_options(key) }
    end
  end

  test "labels ⌘K as the owner's system writes it" do
    request.user_agent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 Chrome/131.0"
    assert_equal "⌘K", hotkey_label("mod+k")

    request.user_agent = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 Chrome/131.0"
    assert_equal "Ctrl+K", hotkey_label("mod+k")
    assert_equal "?", hotkey_label("?")
  end

  private
    def parse(html)
      Nokogiri::HTML5.fragment(html)
    end
end
