require "test_helper"

# What Brain says of how a door's sends are approved. Most doors ask him each time; the opportunities' folders may go under one yes of his that stays
# (J-05, P6-06b), so a sentence that says "each" is false of that one, wherever it is. Nothing here is a list of pages: the sentences are read from
# every text Brain has, and the pages from the routes (RoutePages). It is a check of known wordings (`RULE`, `PARAPHRASES`): one that says it in
# other words passes, and is for whoever reads the diff.
class DoorWordsTest < ActionDispatch::IntegrationTest
  include FakeDrive

  # A sentence that states the rule, and one that also tells the exception. Each sentence answers for itself: another one beside it excuses nothing.
  RULE = Regexp.union(
    /(?<!de )\b(cada|tod[oa]s?|nenhum\w*)( [oa]s?)? (envios?|pastas?|execuç\w+|vez(es)?|pedidos?)\b.*\b(passa\w* por você|sim|aprova\w*|pede\w*|espera\w*)\b/i,
    /\b(nada|nunca|nenhum\w*)\b.*\bsem (o (seu )?sim|a (sua )?aprovação|pedir|perguntar)\b/i,
    /\b(auto-sync (nunca|não)|(brain|agente) nunca) (cria|faz|escreve|envia|manda|põe|mexe)\b.*\b(drive|google|pastas?)\b/i,
    /\bsó\b.*\b(drive|google|pastas?|envi\w+)\b.*\bseu sim\b/i,
    /conteúdo exato|só age sozinho|\bseu sim a cada\b|\bprecisam do dono\b/i)
  EXCEPTION = /um sim (só|à parte|valendo|que você deixa valendo)|pelo sim que você deixa valendo|Auto-sync só faz o que você deixou|Você não deixou o Auto-sync/i

  # What an act with no gate adds to it.
  PRESS = /ou (peça|é) a troca[^.]* de um nome que o próprio Brain deu/

  # The texts that state the rule and say nothing of the exception, each with why it is true.
  TRUE_AS_IT_IS = {
    "extensions.permissions.doors" => "of the doors with no such yes: `doors_with_one_yes` is said of the others",
    "settings.overview.lines.doors.on.one" => "while no such yes stands: `on_with_let` is said while one does",
    "settings.overview.lines.doors.on.other" => "the same",
    "extensions.refusals.door_gate" => "a refusal: the command showed him nothing",
    "reviews.gates.door_page" => "of one item that waits for him",
    "gates.kinds.exact_payload.name" => "the name of one gate, on the dialog that is open",
    "gates.kinds.exact_payload.shows" => "what that dialog shows",
    "mcp.contract.gates.exact_payload" => "the gate of one command, which the standing yes itself has",
    "mcp.instructions" => "what an agent may do, and no agent gives that yes nor sends under it",
    "focus.doors.focus.does" => "of Foco's, with its own exception in the sentence (P-11)",
    "focus.review.why" => "of Foco's plan",
    "app/mcp/prompts/focus.md" => "the same",
    "exports.panel.link_hint" => "of an export, which no such yes covers",
    "configurations.imports.keys.submit_note" => "of the keys of an import",
    "opportunity_drive.page.sync.states.none" => "while he gave none, and the next sentence offers it",
    "opportunity_drive.page.sync.states.ended" => "of one that ended",
    "forms.opportunity_drive.sync_stop.done" => "of one he took back",
    "activities.done_alone.show.rule" => "of what changes inside Brain: the next sentence says what a round does outside it",
    "activities.done_alone.show.empty.text" => "the same"
  }.freeze

  # Of those, the ones a page says while such a yes stands.
  TRUE_ON_A_PAGE = %w[ focus.doors.focus.does focus.review.why exports.panel.link_hint activities.done_alone.show.rule activities.done_alone.show.empty.text ].freeze

  # Ways of saying it that the rule knows, each of which was once missed.
  PARAPHRASES = [
    "Cada envio ainda espera a sua aprovação.", "Cada pasta passa por você.", "Todo envio ao Drive passa por você.", "Todas as pastas esperam o seu sim.",
    "Nada sai desta máquina sem o seu sim.", "Nenhuma pasta é criada sem a sua aprovação.", "O Auto-sync nunca cria nada no seu Drive.",
    "O Brain só escreve no Google com o seu sim, a cada pedido.", "Você deixa um sim só. Cada envio ainda espera a sua aprovação."
  ].freeze

  test "knows the wordings it was given, each sentence by itself" do
    assert_empty PARAPHRASES.reject { silent(it).one? }
    assert_empty silent("Cada envio ainda passa por você, a não ser que você deixe um sim valendo, na página dela.")
  end

  test "every text that says he approves each send tells of the one yes that stays, or is of what has none" do
    stated = texts.select { |_, text| sentences(text).any? { |it| it.match?(RULE) } }
    silent = stated.reject { |key, text| silent(text).empty? || (key.end_with?(".each") && texts.key?(key.sub(/each\z/, "one_yes"))) }.keys

    assert_operator stated.size, :>, 15, "the rule is read"
    assert_equal TRUE_AS_IT_IS.keys.sort, silent.sort, (silent - TRUE_AS_IT_IS.keys).map { "#{it}: #{texts[it]}" }.join("\n")
    assert_empty texts.select { |key, text| key.end_with?(".one_yes", ".one_press") && !text.match?(EXCEPTION) }.keys
  end

  # A name Brain gave changes at his press, with no approval (J-08): what says that each send waits for one tells of that too, of a door that has such an act, and of no other.
  test "every text of how a door's sends are approved has one for a door with an act that has no gate, and only that door says it" do
    ones, presses = %w[ one_yes one_press ].map { |how| texts.select { |key, _| key.end_with?(".#{how}") } }
    assert_operator ones.size, :>=, 6
    assert_equal ones.keys.map { it.delete_suffix("one_yes") }.sort, presses.keys.map { it.delete_suffix("one_press") }.sort
    assert_empty presses.reject { |_, text| sentences(text).select { it.match?(RULE) }.then { |said| said.any? && said.all? { it.match?(PRESS) } } }.keys
    assert_empty texts.select { |key, text| key.end_with?(".one_yes", ".each") && text.match?(PRESS) }.keys

    doors = Brain::Extensions.registry.manifests.flat_map { it.doors.keys }.map { DoorSetting.new(door: it) }
    assert_equal({ "opportunity_drive" => "one_press" }, doors.reject { it.approved == "each" }.to_h { [ it.door, it.approved ] })
    assert_equal %w[ opportunity_drive ], doors.select { it.interactive_only.any? }.map(&:door), "another one needs words of its own"
    folders = drive_door
    folders.define_singleton_method(:interactive_only) { [] }
    assert_equal "one_yes", folders.approved
  end

  test "with that yes in force no page says that each send waits for him, and Rotina says what goes and where it stops" do
    extensions(:focus).then { |focus| acting_as(:owner) { focus.turn_on } }
    get dev_session_path
    2.times { |time| post "/opportunity_drive/sync", params: (time.zero? ? {} : { gate: { ticket: } }), headers: { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/portfolio/pastas" } }
    assert_predicate drive_door, :lets_rounds?

    stating = pages.filter_map do |path|
      get path
      next unless response.media_type == "text/html"

      said = Nokogiri::HTML5(response.body).tap { it.css("script, style, template").remove }.css("p, li, dd, td, span, h1, h2, h3").flat_map { sentences(it.text.squish) }.uniq.select { it.match?(RULE) }
      [ path, said ] if said.any?
    end.to_h

    assert_includes stating.keys, PORTAS
    # The store says of each extension what its own door asks: only that of the folders has a yes that stays.
    others = Brain::Extensions.registry.manifests.reject { it.name.to_s == "opportunity_drive" }
    known = TRUE_ON_A_PAGE.flat_map { sentences(texts.fetch(it)) } + others.flat_map { Extension::Permissions.new([ it ]).lines.grep(/\APorta/) }
    assert_empty stating.transform_values { |said| said.reject { |sentence| sentence.match?(EXCEPTION) || known.any? { sentence.include?(it) } } }.reject { |_, said| said.empty? }

    get "/configuracoes/rotina"
    assert_select "li", text: /Criar no seu Drive a pasta das oportunidades que ainda não têm uma, só enquanto vale o sim que você deixou, à parte; para parar, aperte Parar em Pastas no Drive/
  end

  test "what its extension may do, and what the day's list says of Auto-sync, tell of it" do
    said = ->(name) { Extension::Permissions.new([ Brain::Extensions.registry.manifest(name) ]).lines.grep(/\APorta/).sole }
    assert_match "cada envio passa por você, ou por um sim que você deixa valendo, à parte, na página dela", said.("opportunity_drive")
    assert_no_match EXCEPTION, said.("focus")

    assert_match(/dentro do Brain.*Fora do Brain, o Auto-sync só faz o que você deixou, como a Rotina conta\./, I18n.t("activities.done_alone.show.rule"))
  end

  test "the switch says it too, before he turns the door on and after" do
    acting_as(:owner) { drive_door.turn_off }
    get dev_session_path
    post settings_door_switch_path("opportunity_drive"), headers: { "Accept" => "text/vnd.turbo-stream.html, text/html" }
    assert_match "a não ser que você deixe um sim valendo, à parte, na página dela, ou peça a troca de um nome que o próprio Brain deu", response.body
    post settings_door_switch_path("opportunity_drive"), params: { gate: { ticket: } }
    assert_equal "Pastas de oportunidade ligada. Cada envio ainda espera a sua aprovação, a não ser que você deixe um sim valendo, na página dela, ou peça a troca de um nome que o próprio Brain deu.", flash[:notice]
    get PORTAS
    assert_match PRESS, response.body

    acting_as(:owner) { Extension.find_by!(name: "opportunity_drive").turn_off }
    get new_settings_extension_activation_path("opportunity_drive")
    assert_select "[data-extension-door-restored=opportunity_drive]", text: PRESS
    acting_as(:owner) { drive_door.turn_off }
    get new_settings_extension_activation_path("opportunity_drive")
    assert_select "[data-extension-door-asked=opportunity_drive]", text: PRESS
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

    # The sentences of a text that state the rule and say nothing of the exception.
    def silent(text) = sentences(text).select { it.match?(RULE) && !it.match?(EXCEPTION) }
    def sentences(text) = Array(text).flat_map { it.split(/(?<=[.!?])\s+/) }.uniq
end
