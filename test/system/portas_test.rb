require "application_system_test_case"

# Portas and Privacidade in a browser (P6-08, P6-08b): the default folder by the keyboard, and both pages at a phone's width with all there is.
class PortasSystemTest < ApplicationSystemTestCase
  include DiskFixtures, GoalFolderFixtures

  setup { visit dev_session_path }

  test "changes the default folder with the keyboard, after a refusal said beside the field, and gives it back" do
    visit settings_doors_path(porta: "exports")
    find_field("exports[export_folder]").fill_in with: "/nada-demo"
    find("main h1").click
    page.driver.browser.action.send_keys("t").perform
    assert_selector "#exports-folder-refused[role=alert]", text: "não está neste computador agora"
    assert_field "exports[export_folder]", with: "/nada-demo"

    find_field("exports[export_folder]").fill_in with: his("Contadora").to_s
    find("main h1").click
    page.driver.browser.action.send_keys("t").perform
    assert_selector "[data-export-folder]", text: "“Contadora”"
    assert_no_axe_violations
    page.driver.browser.action.send_keys("b").perform
    assert_selector "[data-export-folder]", text: "a pasta de exportações do Brain"
    assert_nil Export::Defaults.current.folder
  end
end

class PortasMobileSystemTest < MobileSystemTestCase
  setup do
    reduce_motion
    visit dev_session_path
  end

  test "fits both pages on a phone, with doors on, a memory outside and a folder of a long name" do
    %w[ google focus opportunity_drive ].each { |name| Extension.find_or_initialize_by(name:).update!(version: "1.0.0", kind: "official", enabled: true) }
    acting_as(:owner) { DoorSetting.listed.each(&:turn_on) }
    MemorySetup.create!(mode: "full", providers: { "llm" => "anthropic", "embeddings" => "openai", "reranker" => "cohere", "decider" => "typesafe" },
      consents: MemorySetup::SLOTS.index_with { "2026-12-14T10:00:00-03:00" })
    Preference.current.tap { it.export_defaults = { "exports" => { "folder" => "/srv/Dropbox/#{"relatorios_da_padaria_" * 6}" } } }.save!

    [ settings_privacy_path, settings_doors_path(porta: "exports"), settings_doors_path(porta: "opportunity_drive") ].each do |path|
      visit path
      assert_selector "main h1"
      assert_operator page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth"), :<=, 0, path
      # A name of his that wraps has its mark's own padding, 4 px, past its line.
      over = page.evaluate_script("[...document.querySelectorAll('main .card, main .card p, main .card li, main .card dd')].filter(it => !it.closest('.overflow-x-auto') && (it.getBoundingClientRect().right > innerWidth || it.scrollWidth > it.clientWidth + 4)).map(it => it.outerHTML.slice(0, 120))")
      assert_empty over, path
      assert_no_axe_violations
    end
  end

  test "fits a door's register on a phone, whatever the agent wrote, and the older ones are one press away" do
    turn_on "google"
    door = DoorSetting.of([ "docs" ]).sole.tap(&:save!)
    acting_as(:owner) do
      22.times do |n|
        approval = Approval.grant(door, via: "ui", payload: "n#{n}")
        entry = EgressEntry.record_door_run(door: "docs", kind: "drive_doc", payload_digest: approval.payload_digest, harness: harnesses(:claude_code), tools: [], approval:)
        next if n.odd?

        Doors::Attempt.create!(door: "docs", kind: "drive_doc", payload_digest: entry.payload_digest, presence: "owner", actor_kind: "owner", status: "falhou", message: "O Doc não bateu com o que foi aprovado.",
          harness: harnesses(:claude_code), approval:, egress_entry: entry, tools: [], report: { "message" => "fornada_#{"longa" * 90} <b>\u2028fim" }, denials: [ { "tool" => "Bash" } ] * 2, read_back: {})
      end
    end

    visit settings_doors_path(porta: "docs")
    assert_selector "[data-door-run]", count: 20
    with_wide_letters { assert_nothing_past_the_edge }
    assert_nothing_past_the_edge
    assert_no_axe_violations
    click_on "Ver as mais antigas"
    assert_selector "[data-door-run]", count: 2
    assert_operator page.evaluate_script("document.getElementById('door-register').getBoundingClientRect().top"), :<, 400, "the older ones open at the register, not at the top of the page"
    click_on "Voltar às mais novas"
    assert_selector "[data-door-run]", count: 20
    assert_selector "[data-door-run=unanswered]", text: "sem resposta", minimum: 1
  end

  test "fits how a send ended on a phone, however long its words are" do
    turn_on "opportunity_drive"
    payload = { "kind" => "drive_folder", "code" => "OPP-0091" }
    run = Run.create!(kind: "folder_send", status: "falhou", presence: "owner", actor_kind: "owner", arguments: { "door" => "opportunity_drive", "payload" => payload }, created_at: 1.minute.ago)
    run.steps.create!(key: "send", label: "Enviar", position: 0, state: "falhou", message: "fornada_#{"longa" * 90}", finished_at: Time.current)
    EgressEntry.new(purpose: "door.opportunity_drive", classification: "remote", allowed: true, bytes_out: 0, payload_class: "owner_text", door: "opportunity_drive", kind: "drive_folder",
      payload_digest: Approval.digest(payload), harness: harnesses(:claude_code), tools: [], presence: "owner").save!(validate: false)

    visit settings_doors_path(porta: "opportunity_drive")
    assert_selector "[data-door-run=unconfirmed] [data-door-ending]", text: "Ao fim do pedido"
    with_wide_letters { assert_nothing_past_the_edge }
    assert_nothing_past_the_edge
    assert_no_axe_violations
  end

  private
    def assert_nothing_past_the_edge
      assert_operator page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth"), :<=, 0
      over = page.evaluate_script("[...document.querySelectorAll('[data-door-register], [data-door-register] *')].filter(it => it.getBoundingClientRect().right > innerWidth).map(it => it.outerHTML.slice(0, 120))")
      assert_empty over
    end
end
