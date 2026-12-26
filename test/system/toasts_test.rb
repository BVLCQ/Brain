require "application_system_test_case"

# A long notice (#407): it wraps, no wider than a card, clear of the menu's foot on a wide screen and inside a phone's.
module LongNotice
  extend ActiveSupport::Concern

  included do
    setup do
      reduce_motion
      extensions(:hindsight).update!(enabled: true)
      MemorySetup.create!(mode: "none", providers: { "embeddings" => "openai", "reranker" => "zeroentropy" })
      visit dev_session_path
      assert_selector "h1", text: "Início"
    end
  end

  private
    def leave_a_long_notice
      visit settings_memory_path
      click_button "Usar embed"
      assert_selector "#toasts .alert", text: "Sai texto desta máquina para openai e zeroentropy."
    end

    def box(selector)
      evaluate_script("document.querySelector(#{selector.to_json}).getBoundingClientRect().toJSON()")
    end
end

class ToastsTest < ApplicationSystemTestCase
  include LongNotice

  test "keeps a long notice within a card's width, off the menu, on a wide screen" do
    page.current_window.resize_to(1920, 1080)
    leave_a_long_notice
    toast = box("#toasts .alert")

    assert_operator toast["width"], :<=, 448
    assert_operator toast["left"], :>=, box("#shell-sidebar")["right"]
    assert_operator toast["right"], :<=, evaluate_script("window.innerWidth")
  ensure
    page.current_window.resize_to(*self.class::DESKTOP)
  end
end

class ToastsMobileTest < MobileSystemTestCase
  include LongNotice

  test "keeps a long notice inside a phone's width" do
    leave_a_long_notice
    toast = box("#toasts .alert")

    assert_operator toast["left"], :>=, 0
    assert_operator toast["right"], :<=, 390
    assert_operator evaluate_script("document.documentElement.scrollWidth"), :<=, 390
  end
end
