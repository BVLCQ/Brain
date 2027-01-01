require "application_system_test_case"
require "support/other_memory_server"

# Memória's two places in a browser (P5-14, the pick A of `memoria-servidor`), by keyboard and by mouse: `o` opens the form, ↵ tests, a
# letter typed after a test takes its result away, ⌘↵ uses the server, and `h` asks before coming back.
class MemoryOtherServerScreenTest < ApplicationSystemTestCase
  include OtherMemoryServer

  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
    visit settings_memory_path
  end

  test "goes to another server and comes back, by keyboard alone" do
    find("body").send_keys("o")
    assert_field "Endereço do servidor", focused: true
    assert_button "Usar este servidor", disabled: true

    find_field("Endereço do servidor").send_keys(THERE)
    find_field("Chave dele").send_keys(KEY, :enter)
    assert_selector "[data-memory-server-answer=ready]", text: "aceitou a chave"
    assert_button "Usar este servidor", disabled: false
    assert_field "Chave dele", with: KEY

    find_field("Endereço do servidor").send_keys("x")
    assert_selector "[data-memory-server-answer=untested]"
    assert_button "Usar este servidor", disabled: true
    find_field("Endereço do servidor").send_keys(%i[ control enter ])
    assert_not MemorySetup.current.elsewhere?, "nothing to use"

    find_field("Endereço do servidor").send_keys(:backspace, :enter)
    assert_selector "[data-memory-server-answer=ready]"
    find_field("Endereço do servidor").send_keys(%i[ control enter ])
    assert_selector "[data-memory-where=there]", text: "memoria.forno-demo.example"

    find("body").send_keys("h")
    assert_selector "dialog[open]#memory-server-back", text: "O que já foi para lá continua lá."
    click_button "Voltar para este computador"
    assert_selector "[data-memory-where=here]"
    assert_not MemorySetup.current.elsewhere?
  end

  test "fits a phone's width in both themes, with the form open" do
    current_window.resize_to(390, 844)
    visit settings_memory_path(servidor: "outro")
    assert_field "Endereço do servidor"

    %w[ light dark ].each do |theme|
      execute_script "document.documentElement.dataset.theme = arguments[0]", theme
      assert_operator evaluate_script("document.documentElement.scrollWidth"), :<=, evaluate_script("document.documentElement.clientWidth"), theme
    end
  ensure
    current_window.resize_to(*self.class::DESKTOP)
  end
end
