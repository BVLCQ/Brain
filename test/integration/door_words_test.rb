require "test_helper"

# What Brain says of how a door's sends are approved. Most doors ask him each time; the opportunities' folders may go under one yes of his that stays
# (J-05, P6-06b), so a sentence that says "each" is false of that one, wherever it is. Nothing here is a list of pages: the sentences are read from
# every text Brain has, and the pages from the routes (RoutePages).
class DoorWordsTest < ActionDispatch::IntegrationTest
  include FakeDrive

  # A sentence that states the rule, and one that also tells the exception.
  RULE = /\bcada (envio|pasta|execução|vez)\b.*\b(passa por você|sim|aprova\w*|pede|espera)\b|conteúdo exato|só age sozinho|nada vai ao drive sem|\bseu sim a cada\b|\bprecisam do dono\b/i
  EXCEPTION = /um sim (só|à parte|valendo|que você deixa valendo)|pelo sim que você deixa valendo|Auto-sync só faz o que você deixou|Você não deixou o Auto-sync/i

  # The texts that state the rule and say nothing of the exception, each with why it is true.
  TRUE_AS_IT_IS = {
    "extensions.permissions.doors" => "of the doors with no such yes: `doors_with_one_yes` is said of the others",
    "settings.overview.lines.doors.on.one" => "while no such yes stands: `on_with_let` is said while one does",
    "settings.overview.lines.doors.on.other" => "the same",
    "extensions.refusals.door_gate" => "a refusal: the command showed him nothing",
    "reviews.gates.door_page" => "of one item that waits for him",
    "mcp.contract.gates.exact_payload" => "the gate of one command, which the standing yes itself has",
    "mcp.instructions" => "what an agent may do, and no agent gives that yes nor sends under it",
    "focus.doors.focus.does" => "of Foco's, with its own exception in the sentence (P-11)"
  }.freeze

  test "every text that says he approves each send tells of the one yes that stays, or is of what has none" do
    stated = texts.select { |_, text| sentences(text).any? { |it| it.match?(RULE) } }
    silent = stated.reject { |key, text| text.match?(EXCEPTION) || (key.end_with?(".each") && texts.key?(key.sub(/each\z/, "one_yes"))) }.keys

    assert_operator stated.size, :>, 15, "the rule is read"
    assert_equal TRUE_AS_IT_IS.keys.sort, silent.sort
    assert_empty texts.select { |key, text| key.end_with?(".one_yes") && !text.match?(EXCEPTION) }.keys
  end

  test "with that yes in force no page says that each send waits for him, and Rotina says what goes and where it stops" do
    extensions(:focus).then { |focus| acting_as(:owner) { focus.turn_on } }
    get dev_session_path
    2.times { |time| post "/opportunity_drive/sync", params: (time.zero? ? {} : { gate: { ticket: } }), headers: { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/portfolio/pastas" } }
    assert_predicate drive_door, :lets_rounds?

    stating = pages.filter_map do |path|
      get path
      next unless response.media_type == "text/html"

      said = Nokogiri::HTML5(response.body).tap { it.css("script, style, template").remove }.css("p, li, dd, td, span, h1, h2, h3").map { it.text.squish }.uniq.select { |text| sentences(text).any? { it.match?(RULE) } }
      [ path, said ] if said.any?
    end.to_h

    assert_includes stating.keys, PORTAS
    assert_empty stating.transform_values { |said| said.reject { it.match?(EXCEPTION) || it.include?("menos uma: o Auto-sync tira sozinho") } }.reject { |_, said| said.empty? }

    get "/configuracoes/rotina"
    assert_select "li", text: /Criar no seu Drive a pasta das oportunidades que ainda não têm uma, só enquanto vale o sim que você deixou, à parte; para parar, aperte Parar em Pastas no Drive/
  end

  test "the switch says it too, before he turns the door on and after" do
    acting_as(:owner) { drive_door.turn_off }
    get dev_session_path
    post settings_door_switch_path("opportunity_drive"), headers: { "Accept" => "text/vnd.turbo-stream.html, text/html" }
    assert_match "a não ser que você deixe um sim valendo, à parte, na página dela", response.body
    post settings_door_switch_path("opportunity_drive"), params: { gate: { ticket: } }
    assert_equal "Pastas de oportunidade ligada. Cada envio ainda passa por você, a não ser que você deixe um sim valendo, na página dela.", flash[:notice]

    acting_as(:owner) { Extension.find_by!(name: "opportunity_drive").turn_off }
    get new_settings_extension_activation_path("opportunity_drive")
    assert_select "[data-extension-door-restored=opportunity_drive]", text: /a não ser que você deixe um sim valendo, à parte, na página dela/
    acting_as(:owner) { drive_door.turn_off }
    get new_settings_extension_activation_path("opportunity_drive")
    assert_select "[data-extension-door-asked=opportunity_drive]", text: /a não ser que você deixe um sim valendo, à parte, na página dela/
  end

  setup { open_the_drive }

  private
    PORTAS = "/configuracoes/portas?porta=opportunity_drive"

    # Every page, that door's on Portas and the dialog that turns its extension on, with the door asked for and with it back as it was.
    def pages
      # Portas opens on its first door, which has no such yes: that one's words are its own.
      RoutePages.all - [ settings_doors_path ] + [ PORTAS, activity_path, new_settings_extension_deactivation_path("opportunity_drive") ]
    end

    def ticket = response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1]

    # Each text by its key: the Core's and the extensions' locales, the manifests' summaries, and what the agents are told to follow.
    def texts
      @texts ||= begin
        locales = Rails.root.glob("{config/locales/pt-BR.yml,config/locales/pt-BR/*.yml,extensions/*/config/locales/pt-BR.yml}")
        all = locales.reduce({}) { |found, file| found.merge(flat(YAML.load_file(file, aliases: true).fetch("pt-BR"))) }
        all.merge!(Rails.root.glob("extensions/*/extension.yml").to_h { [ it.relative_path_from(Rails.root).to_s, YAML.load_file(it)["summary"].to_s ] })
        all.merge(Rails.root.glob("{app/mcp/prompts,extensions/*/mcp/prompts}/*.md").to_h { [ it.relative_path_from(Rails.root).to_s, it.read.squish ] })
      end
    end

    def flat(tree, at = nil)
      case tree
      when Hash then tree.reduce({}) { |all, (key, inner)| all.merge(flat(inner, [ at, key ].compact.join("."))) }
      when Array then flat(tree.each_with_index.to_h { |inner, index| [ index, inner ] }, at)
      else { at => tree.to_s }
      end
    end

    def sentences(text) = Array(text).flat_map { it.split(/(?<=[.!?])\s+/) }.uniq
end
