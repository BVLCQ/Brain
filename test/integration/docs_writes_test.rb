require "test_helper"

# The document links' writes (P3-11c, K-02; Brain 2's `doc link`/`doc unlink`): the Core's `docs.link` and
# `docs.unlink` at the Core's one door on both faces, held to every presence. The JSON face answers the agents (a fact:
# every voice the policy allows, the provenance an agent states); the owner's Arquivos › Ligar opens the Core command's
# form over the record's page — an extension's, drawn from the page registry — with the picker over the inbox's and the
# processed originals, and lands back on it with the toast's Desfazer. A refused save answers the form back with what
# was typed, in the owner's words (pitfall 9). The pages read their links only through the public read
# (`Brain::Extensions::Docs`), and say none while the record's extension is off.
class DocsWritesTest < ActionDispatch::IntegrationTest
  include McpCalls

  setup :let_agents_bring_all

  TOKENS = {
    "agente" => { client_id: "claude-code", scopes: %w[ read write ] },
    "agente-relay" => { client_id: "claude-code", scopes: %w[ read write relay ] },
    "auto-sync" => { client_id: "auto-sync", scopes: %w[ read write ], presence: "unattended" },
    "leitura" => { client_id: "claude-code", scopes: %w[ read ] }
  }.freeze
  PROV = { prov: "observado", source: "SRC-0001" }.freeze
  PLAYBOOK = "https://example.com/playbooks/fornada-da-manha"
  DRIVE_PLAYBOOK = "https://docs.google.com/document/d/1AbCdEfGhIjKlMnOp/edit"
  # A Turbo form submit from a page of Brain's, as the owner's browser sends one.
  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/portfolio/OPP-0091" }.freeze

  setup do
    acting_as(:owner) do
      extensions(:processes).turn_on
      extensions(:opportunities).turn_on
      extensions(:google).turn_on
    end
  end

  # -- the catalog ---------------------------------------------------------------------------------------------------------

  test "serves the two commands in the catalog with their owner, verbs and addresses, as Core commands" do
    entries = Brain::Commands::Catalog.entries.select { it.name.start_with?("docs.") }

    assert_equal({
      "docs.link" => [ "POST", "/documentos/ligar", "core", "none", true ],
      "docs.unlink" => [ "DELETE", "/documentos/desligar", "core", "none", true ]
    }, entries.to_h { [ it.name, [ it.verb, it.path, it.owner, it.gate, it.ui ] ] })
    entries.each do |entry|
      assert_equal :none, entry.declaration.params.dig("prov", :input),
        "#{entry.name} declares the provenance as the Core does: never a field of a form"
    end
  end

  # -- the JSON face -------------------------------------------------------------------------------------------------------

  test "answers an agent's link: the event names the caller, with the provenance it states" do
    assert_difference -> { DocLink.count }, 1 do
      as_token("agente") { post_json "/documentos/ligar", { target: "OPP-0091", kind: "planilha", ref: "SRC-0903", title: "Receitas de Natal", **PROV } }
    end

    assert_response :success
    link = DocLink.sole
    assert_equal [ "OPP-0091", "planilha", "SRC-0903", "Receitas de Natal" ], link.values_at(:target_code, :kind, :ref, :title)
    assert_equal [ "agent", "observado", "SRC-0001" ], link.events.sole.values_at(:presence, :prov, :source)
    assert_equal({ "target" => "OPP-0091", "kind" => "planilha", "ref" => "SRC-0903", "watch" => false }, link.events.sole.particulars["after"].slice("target", "kind", "ref", "watch"))
    assert_equal [ "OPP-0091", "planilha", "SRC-0903", "Receitas de Natal", false ], response.parsed_body["data"].values_at("target", "kind", "ref", "title", "watch")
  end

  test "keeps the owner's words a relay brings, and answers the unattended run as the fact it is" do
    as_token("agente-relay") { post_json "/documentos/ligar", { target: "OPP-0091", kind: "one-pager", ref: "1AbCdEfGhIjKlMnOp", quote: "pode ligar o one-pager" } }
    assert_response :success
    assert_equal [ "agent", "pode ligar o one-pager" ], DocLink.sole.events.sole.values_at(:presence, :quote)

    DocLink.destroy_all
    as_token("auto-sync") { post_json "/documentos/ligar", { target: "PROC-0091", kind: "outro", ref: "SRC-0905", **PROV } }
    assert_response :success
    assert_equal "unattended", DocLink.sole.events.sole.presence, "a link is a fact: the nightly run may make one"
  end

  test "refuses a link to a record that is not there, a kind it does not know, and a blank ref, in Brain's words" do
    as_token("agente") { post_json "/documentos/ligar", { target: "OPP-0404", kind: "outro", ref: "SRC-0901", **PROV } }
    assert_equal [ "validation", "target" ], response.parsed_body["error"].values_at("code", "field")
    assert_match(/não é um processo nem uma oportunidade que existe/, response.parsed_body.dig("error", "message"))

    as_token("agente") { post_json "/documentos/ligar", { target: "OPP-0091", kind: "video", ref: "SRC-0901", **PROV } }
    assert_equal [ "usage", "kind" ], response.parsed_body["error"].values_at("code", "field")
    assert_match(/precisa ser um destes/, response.parsed_body.dig("error", "message"))

    as_token("agente") { post_json "/documentos/ligar", { target: "OPP-0091", kind: "outro", ref: "  ", **PROV } }
    assert_equal [ "validation", "ref" ], response.parsed_body["error"].values_at("code", "field")
    assert_match(/diga onde está o documento/, response.parsed_body.dig("error", "message"))

    as_token("agente") { post_json "/documentos/ligar", { target: "TASK-0901", kind: "outro", ref: "SRC-0901", **PROV } }
    assert_equal "validation", response.parsed_body.dig("error", "code"), "a Core record is no target"

    { "SRC\u0000-0901" => /caractere de controle/, "\u200B" => /diga onde está o documento/, "ã" * 1_001 => /passa de 2000 bytes/ }.each do |ref, words|
      as_token("agente") { post_json "/documentos/ligar", { target: "OPP-0091", kind: "outro", ref:, **PROV } }
      assert_equal [ "validation", "ref" ], response.parsed_body["error"].values_at("code", "field")
      assert_match words, response.parsed_body.dig("error", "message")
    end

    as_token("agente") { post_json "/documentos/ligar", { target: "PROC-0091", kind: "playbook", ref: "SRC-0901", watch: true, **PROV } }
    assert_match(/acompanhar pede um documento do Drive/, response.parsed_body.dig("error", "message"))
    assert_empty DocLink.all
  end

  test "refuses a link with no kind, on the page, over JSON and over MCP" do
    sign_in
    link = { target: "PROC-0091", ref: "https://docs.example.com/forno" }

    assert_no_difference "DocLink.count" do
      post_json "/documentos/ligar", link
      assert_response :bad_request
      assert_equal [ "usage", "kind" ], response.parsed_body["error"].values_at("code", "field")

      post "/documentos/ligar", params: { doc_link: link }, headers: PAGE
      assert_response :unprocessable_content
      assert_select "dialog#form-dialog[data-form-dialog='docs.link'] [data-field=kind] [data-field-error]"

      body, = mcp_call("brain_portfolio", { action: "link", params: link.merge(prov: "observado", source: "conversa") }, token: mcp_token(:write))
      assert_equal [ "usage", "kind" ], body["error"].values_at("code", "field")
    end
  end

  test "unlinks a document and watches a Drive playbook, the source going when no link watches it" do
    acting_as(:owner) { DocLink.link(target: "OPP-0091", kind: "playbook", ref: DRIVE_PLAYBOOK, watch: true) }

    as_token("agente-relay") { delete "/documentos/desligar.json", params: { target: "opp-91", ref: DRIVE_PLAYBOOK, quote: "pode desligar" }.to_json, headers: token_headers }
    assert_response :success
    assert_empty DocLink.all
    assert_empty Source.where(kind: "drive-doc"), "the watched source goes with the last link that watched it"
    event = Event.find_by(action: "doc_unlinked")
    assert_equal "agent", event.presence
    assert_equal({ "target" => "OPP-0091", "kind" => "playbook", "ref" => DRIVE_PLAYBOOK }, event.particulars["before"].slice("target", "kind", "ref"))
    assert_equal({ "target" => "OPP-0091", "ref" => DRIVE_PLAYBOOK }, response.parsed_body["data"].slice("target", "ref"))

    as_token("agente") { post_json "/documentos/desligar", { target: "OPP-0091", ref: PLAYBOOK, **PROV } }
    assert_response :not_found, "a ref that is not linked is nothing to unlink"
  end

  # #71: a watched link lists a source, and what Brain reads is the owner's; what he linked or took off is his too (#70).
  # A relay token that brings no words of his is an agent alone.
  test "keeps watching, the owner's link and his unlink from an agent alone and an unattended run, over JSON and MCP, undo included" do
    watched = { target: "OPP-0091", kind: "playbook", ref: DRIVE_PLAYBOOK, watch: true }
    named = watched.slice(:target, :ref)
    assert_kept_from_agents(/vigiar põe uma fonte em Fontes/) { |via| via.call("link", "/documentos/ligar", :post, watched) }

    acting_as(:owner) { DocLink.link(**watched) }
    linked = Event.find_by(action: "doc_linked")
    assert_kept_from_agents(/ligado pelo dono/) { |via| via.call("unlink", "/documentos/desligar", :delete, named) }
    assert_kept_from_agents(/ligado pelo dono/) { |via| via.call("link", "/documentos/ligar", :post, watched.except(:watch)) }
    assert_kept_from_agents(/o que o dono fez só ele desfaz/) { |via| via.call("undo", "/eventos/#{linked.id}/desfazer", :post, {}, event_id: linked.id) }

    acting_as(:owner) { linked.undo }
    unlinked = Event.find_by(action: "doc_unlinked")
    assert_kept_from_agents(/o que o dono fez só ele desfaz/) { |via| via.call("undo", "/eventos/#{unlinked.id}/desfazer", :post, {}, event_id: unlinked.id) }
    assert_kept_from_agents(/o dono desligou este documento/) { |via| via.call("link", "/documentos/ligar", :post, watched.except(:watch)) }

    as_token("agente-relay") { post_json "/eventos/#{unlinked.id}/desfazer", { quote: "pode ligar de novo" } }
    assert_response :success
    assert_equal [ true, "1AbCdEfGhIjKlMnOp" ], [ DocLink.sole.watch, Source.sole.key ]
    body, failed = mcp_call("brain_portfolio", { action: "unlink", params: named, quote: "pode desligar" }, token: mcp_token(:relay))
    assert_not failed, body.inspect
    assert_equal [ 0, 0 ], [ DocLink.count, Source.count ]
    assert_equal [ [ "source_removed", "pode desligar" ], [ "doc_unlinked", "pode desligar" ] ].sort,
      Event.where(eventable_type: %w[ DocLink Source ]).order(:id).last(2).map { [ it.action, it.quote ] }.sort
  end

  test "keeps an original the owner took off however an agent writes its code, over JSON and MCP" do
    sign_in
    post "/documentos/ligar", params: { target: "OPP-0091", kind: "outro", ref: "SRC-0901" }, headers: PAGE
    delete "/documentos/desligar", params: { target: "OPP-0091", ref: "src-901" }, headers: PAGE
    assert_redirected_to "/portfolio/OPP-0091"
    assert_empty DocLink.all, "his own page takes any spelling too"

    [ "SRC-0901", "src-901", "SRC-901", "/documentos/SRC-0901" ].each do |ref|
      assert_kept_from_agents(/o dono desligou este documento/) { |via| via.call("link", "/documentos/ligar", :post, { target: "OPP-0091", kind: "outro", ref: }) }
    end
  end

  # PR #107's reviewer linked each pair on the page and only the second stayed.
  test "keeps both of two documents that look alike, on the page and over JSON, and says what left when one takes a place" do
    drive = "https://docs.google.com/document/d/1AbCdEfGhIjKlMnOp/edit"
    pairs = [
      %w[ https://mail.google.com/mail/u/0/#inbox/AAA https://mail.google.com/mail/u/0/#inbox/BBB ], %w[ https://padaria.com/a%E7o.pdf https://padaria.com/ao.pdf ],
      %w[ https://a.com.br/documentos/A-12 https://b.com.br/documentos/A-12 ], [ "https://jira.padaria.com/browse/PAO-1?src=#{drive}", drive ],
      %w[ https://keep.google.com/#NOTE/1abc https://keep.google.com/#NOTE/2abc ], %w[ https://outlook.office.com/mail/#id=AAA https://outlook.office.com/mail/#id=BBB ],
      %w[ https://app.padaria.com/#pedido-12 https://app.padaria.com/#pedido-13 ]
    ]
    pairs.flat_map { [ it, it.reverse ] }.each do |pair|
      sign_in
      pair.each { |ref| post "/documentos/ligar", params: { target: "OPP-0091", kind: "outro", ref: }, headers: PAGE }
      get "/portfolio/OPP-0091"
      assert_equal pair, css_select("[data-doc]").map { it["data-doc"] }, "both stay on the page"
      acting_as(:owner) { DocLink.destroy_all }

      pair.each do |ref|
        as_token("agente-relay") { post_json "/documentos/ligar", { target: "OPP-0091", kind: "outro", ref:, quote: "pode ligar" } }
        assert_equal [ true, nil ], [ response.parsed_body["ok"], response.parsed_body.dig("data", "replaced") ], ref
      end
      assert_equal pair, DocLink.order(:id).pluck(:ref)
      acting_as(:owner) { DocLink.destroy_all }
    end
  end

  test "names in the toast and in the JSON answer the link another took the place of" do
    sign_in
    post "/documentos/ligar", params: { target: "OPP-0091", kind: "planilha", ref: "SRC-0901", title: "Custos <b>do</b> forno" }, headers: PAGE
    post "/documentos/ligar", params: { target: "OPP-0091", kind: "outro", ref: "src-901" }, headers: PAGE
    follow_redirect!
    assert_equal "OPP-0091 · documento ligado no lugar do que já estava lá: Custos <b>do</b> forno · SRC-0901 (planilha).", css_select("#toasts .alert span").first.text
    undo_from_toast
    assert_equal [ [ "SRC-0901", "planilha", "Custos <b>do</b> forno" ] ], DocLink.pluck(:ref, :kind, :title)

    as_token("agente-relay") { post_json "/documentos/ligar", { target: "OPP-0091", kind: "outro", ref: "SRC-901", quote: "pode trocar" } }
    assert_equal({ "kind" => "planilha", "ref" => "SRC-0901", "title" => "Custos <b>do</b> forno", "watch" => false }, response.parsed_body.dig("data", "replaced"))
    assert_match(/no lugar do que já estava lá/, response.parsed_body["summary"])
  end

  test "answers Desfazer on a source that is gone in the owner's words, never with an error page" do
    listed = "1abcdefghijklmnop"
    acting_as(:owner) { Extension.turn_on("opportunity_drive", consent: %w[ opportunity_drive ]); DocLink.link(target: "OPP-0091", kind: "playbook", ref: listed, watch: true) }
    acting_as(:unattended) { Source.list_for_door("opportunity_drive", kind: "drive-doc", key: listed, extension: "opportunity_drive") }
    acting_as(:owner) { Event.where(action: "source_listed").sole.undo }
    sign_in

    post event_undo_path(event_id: Event.where(action: "source_added").sole.id), headers: PAGE
    assert_response :see_other
    follow_redirect!
    assert_select "#toasts .alert", text: /#{Regexp.escape(I18n.t("events.undos.refused.record_gone"))}/
  end

  test "keeps the source the owner had added when he undoes only the link's event from the history" do
    listed = "1abcdefghijklmnop"
    source = acting_as(:owner) { Source.add(kind: "drive-doc", key: listed) }
    sign_in
    post "/documentos/ligar", params: { target: "OPP-0091", kind: "playbook", ref: listed, watch: "true" }, headers: PAGE
    delete settings_source_entry_path(source), headers: PAGE
    assert_empty Source.all

    post event_undo_path(event_id: Event.where(action: "doc_linked").last.id), headers: PAGE
    assert_equal [ source.id, true ], [ Source.sole.id, DocLink.sole.watch ]
    delete "/documentos/desligar", params: { target: "OPP-0091", ref: listed }, headers: PAGE
    assert_equal [ [ source.id ], 0 ], [ Source.ids, DocLink.count ]
  end

  test "watches from the owner's form, the toast's Desfazer taking the link and its source, and Fontes' Tirar the other way" do
    sign_in
    post "/documentos/ligar", params: { target: "OPP-0091", kind: "playbook", ref: DRIVE_PLAYBOOK, watch: "true" }, headers: PAGE
    source = Source.sole
    follow_redirect!
    undo_from_toast
    assert_equal [ 0, 0 ], [ DocLink.count, Source.count ], "one press takes back the whole of what one press did"

    post event_undo_path(event_id: Event.find_by(action: "doc_unlinked").id)
    assert_equal [ source.id, true ], [ Source.sole.id, DocLink.sole.watch ]

    delete settings_source_entry_path(source), headers: PAGE
    assert_redirected_to settings_sources_path
    follow_redirect!
    assert_equal [ 0, false ], [ Source.count, DocLink.sole.watch ], "off Fontes, and the document still linked"
    undo_from_toast
    assert_equal [ source.id, true ], [ Source.sole.id, DocLink.sole.watch ]

    delete "/documentos/desligar", params: { target: "OPP-0091", ref: DRIVE_PLAYBOOK }, headers: PAGE
    follow_redirect!
    assert_equal source.id, Source.sole.id, "he asked for it back, so it is his: the unlink leaves it"
    undo_from_toast
    assert_equal [ source.id, true ], [ Source.sole.id, DocLink.sole.watch ]
  end

  test "links by any form of the code, and a link again takes the older one's place" do
    as_token("agente") { post_json "/documentos/ligar", { target: "proc-91", kind: "outro", ref: "SRC-0901", title: "Primeira", **PROV } }
    as_token("agente") { post_json "/documentos/ligar", { target: "PROC-0091", kind: "playbook", ref: "SRC-0901", title: "O manual do forno", **PROV } }

    assert_response :success
    assert_equal [ "playbook", "O manual do forno" ], DocLink.sole.values_at(:kind, :title)
    assert_equal %w[ doc_linked doc_linked ], DocLink.sole.events.order(:id).pluck(:action)
    assert_equal({ "kind" => "outro", "title" => "Primeira" }, DocLink.sole.events.order(:id).last.particulars["before"].slice("kind", "title"))
  end

  test "carries a title with line separators and answers the ficha's docs with it unharmed" do
    as_token("agente") { post_json "/documentos/ligar", { target: "OPP-0091", kind: "outro", ref: "SRC-0902", title: "planta\u2028da reforma\u2029final\u0085", **PROV } }
    assert_response :success

    sign_in
    get "/portfolio/OPP-0091"
    assert_response :success
    assert_select "[data-doc='SRC-0902']"
    assert_no_broken_text "the separators are escaped, never a broken page"
  end

  # -- the undo ------------------------------------------------------------------------------------------------------------

  test "undoes a link from the toast, which unlinks it, and undoes the unlink, which links it again" do
    sign_in
    post "/documentos/ligar", params: { target: "OPP-0091", kind: "playbook", ref: PLAYBOOK, title: "Playbook da fornada" }, headers: PAGE
    assert_redirected_to "/portfolio/OPP-0091"
    follow_redirect!
    assert_select "#toasts .alert", text: /OPP-0091 · documento ligado/
    assert_select "#toasts form[action*='/desfazer']"

    undo_from_toast
    assert_empty DocLink.all
    undo = Event.find_by(action: "doc_unlinked")
    assert undo, "the undo records its own event, pointing back"

    # The undo of the undo is the drawer's redo — the undo's toast offers none — taken here by the command itself.
    post event_undo_path(event_id: undo.id)
    assert_equal PLAYBOOK, DocLink.sole.ref, "the undo of the undo links it again"
    assert_equal %w[ doc_linked doc_unlinked doc_linked ], Event.where(action: %w[ doc_linked doc_unlinked ]).order(:id).pluck(:action)
  end

  test "undoes an unlink from the toast, which links the document again" do
    acting_as(:owner) { DocLink.link(target: "PROC-0091", kind: "planilha", ref: "SRC-0903", title: "Receitas") }

    sign_in
    delete "/documentos/desligar", params: { target: "PROC-0091", ref: "SRC-0903" }, headers: PAGE
    assert_redirected_to "/portfolio/processos/PROC-0091"
    assert_empty DocLink.all

    follow_redirect!
    assert_select "#toasts .alert", text: /documento desligado: Receitas/
    assert_select "#toasts .alert", text: /O documento continua onde está/
    assert_select "#toasts form[action*='/desfazer']"

    undo_from_toast
    assert_equal [ "SRC-0903", "planilha", "Receitas" ], DocLink.sole.values_at(:ref, :kind, :title)
  end

  # -- the owner's page ----------------------------------------------------------------------------------------------------

  test "gives the record's page its Arquivos section, with Ligar (l) and one Desligar per link" do
    acting_as(:owner) do
      DocLink.link(target: "OPP-0091", kind: "playbook", ref: PLAYBOOK, title: "Playbook da fornada")
      DocLink.link(target: "OPP-0091", kind: "one-pager", ref: "1AbCdEfGhIjKlMnOp", watch: true)
      DocLink.link(target: "OPP-0091", kind: "apresentacao", ref: "SRC-0902")
    end

    sign_in
    get "/portfolio/OPP-0091"
    assert_select "[data-docs] h3", text: "Arquivos"
    assert_select "a[data-command='doc-link'][aria-keyshortcuts='l'][href='/documentos/ligar/OPP-0091']", text: "Ligar documento"
    assert_select "[data-docs-list] [data-doc]", count: 3
    assert_select "[data-doc='#{PLAYBOOK}']" do
      assert_select ".badge", text: "playbook"
      assert_select "span", text: "Playbook da fornada"
    end
    assert_select "[data-doc='1AbCdEfGhIjKlMnOp'] .badge", text: /vigiado/
    assert_select "[data-doc='SRC-0902'] .badge", text: "apresentação"
    assert_select "[data-docs] a[data-command='doc-unlink']", count: 3
    assert_select "[data-docs] a[data-command='doc-unlink'][href^='/documentos/desligar/OPP-0091?ref=']", count: 3
    assert_select "[data-doc='#{PLAYBOOK}'] a[data-command='doc-unlink']", text: "Desligar"
    assert_no_broken_text

    get "/portfolio/processos/PROC-0091"
    assert_select "[data-docs] h3", text: "Arquivos"
    assert_select "a[data-command='doc-link'][aria-keyshortcuts='l'][href='/documentos/ligar/PROC-0091']"
    assert_select "[data-docs] [data-empty]", text: /Nenhum documento ligado\./ do
      assert_select "[data-next-step]", { text: /Ligar documento \(l\)/ }, "the empty state teaches its next step (E-19)"
    end
  end

  test "shows a ref an agent brought as text, never as a live link, whatever scheme it carries" do
    hostile = %(javascript:alert("x")/../../a'b)
    acting_as(:owner) { DocLink.link(target: "OPP-0091", kind: "outro", ref: hostile) }

    sign_in
    get "/portfolio/OPP-0091"
    assert_select "[data-docs-list] [data-doc]", count: 1
    assert_select "a[href^='javascript:']", { count: 0 }, "a hostile ref never becomes a link"
    assert_select "[data-docs-list] a", count: 1 do
      assert_select "[href^='/documentos/desligar/']", { count: 1 }, "the row's one link is the Desligar, a page of Brain's"
    end
    assert_select "[data-docs-list] span", text: hostile
    assert_no_broken_text
  end

  test "draws the Ligar form over the record's page, from the command's declaration, with the picker's originals" do
    sign_in
    get "/documentos/ligar/OPP-0091"

    assert_response :success
    assert_select "h1", text: "Portfólio"
    assert_select "dialog#form-dialog[data-form-dialog='docs.link']" do
      assert_select "h2", text: "Ligar documento a OPP-0091"
      assert_select "form[action='/documentos/ligar'][method=post] button[type=submit]", text: /Ligar/
      assert_select "input[type=hidden][name='doc_link[target]'][value='OPP-0091']"
      assert_select "[data-field=kind] select option", count: DocLink::KINDS.size
      assert_select "[data-field=kind] select option[selected][value='playbook']"
      assert_select "[data-field=kind] select option[value='apresentacao']", { text: "apresentação" }, "never the enum's name"
      assert_select "[data-field=ref] [data-controller~=combobox]"
      assert_select "[data-field=title] input[type=text]"
      assert_select "[data-field=watch] select option", count: 2
      assert_select "[data-field=prov], [data-field=source]", { count: 0 }, "the provenance is no field of a form"
    end
    assert_no_broken_text

    get form_options_path("originals"), headers: { "Accept" => "text/html" }
    assert_response :success
    assert_match(/SRC-0901/, response.body)
    assert_match(/processado/, response.body)
    assert_no_match(/descartado/, response.body, "a descartado original is no document to link")
  end

  test "answers a HEAD of the two forms as their GET" do
    acting_as(:owner) { DocLink.link(target: "OPP-0091", kind: "outro", ref: "SRC-0902") }
    sign_in

    head "/documentos/ligar/OPP-0091"
    assert_response :success
    head "/documentos/desligar/OPP-0091?ref=SRC-0902"
    assert_response :success
    head "/documentos/ligar/OPP-9999"
    assert_response :not_found
  end

  test "offers the address the owner pastes in the picker whole, and never one cut short" do
    sign_in
    url = "https://docs.google.com/document/d/1AbCdEfGhIjKlMnOp/edit?x=#{"a" * 300}"
    get form_options_path("originals"), params: { q: url }, headers: { "Accept" => "text/html" }
    assert_equal [ url ], css_select("[role=option]").map { it["data-value"] }

    get form_options_path("originals"), params: { q: "https://exemplo.com/".ljust(DocLink::REF_MAX + 50, "a") }, headers: { "Accept" => "text/html" }
    assert_select "[role=option]", { count: 0 }, "an address longer than a link holds is not offered as another one"
  end

  test "shows a document an agent named as one clean line in the row, the dialog and the toast" do
    forged = "Receita\u2028Desligar o documento de OPP-0092\u2029\u0085\u202Eoãp\u2066\e[31m"
    clean = "Receita Desligar o documento de OPP-0092 oãp"
    as_token("agente") { post_json "/documentos/ligar", { target: "OPP-0091", kind: "outro", ref: "SRC-0902", title: forged, **PROV } }
    assert_response :success

    sign_in
    get "/portfolio/OPP-0091"
    assert_equal [ clean ], css_select("[data-doc='SRC-0902'] span.truncate").map(&:text)
    get "/documentos/desligar/OPP-0091", params: { ref: "SRC-0902" }
    assert_equal "Desligar o documento de OPP-0091: #{clean}", css_select("dialog#form-dialog h2").sole.text
    delete "/documentos/desligar", params: { target: "OPP-0091", ref: "SRC-0902" }, headers: PAGE
    follow_redirect!
    assert_equal "OPP-0091 · documento desligado: #{clean}. O documento continua onde está.", css_select("#toasts .alert span").first.text
    assert_equal forged, Event.find_by(action: "doc_unlinked").particulars.dig("before", "title"), "the history keeps what was written"
  end

  test "puts the Ligar form back with what was typed when the server refuses, the refusal beside its field" do
    sign_in
    post "/documentos/ligar", params: { target: "OPP-0091", kind: "outro", ref: "" }, headers: PAGE

    assert_response :unprocessable_content
    assert_select "dialog#form-dialog[data-form-dialog='docs.link'] [data-form-error], dialog#form-dialog[data-form-dialog='docs.link'] [data-field=ref] [data-field-error]",
      text: /diga onde está o documento/
    assert_select "dialog#form-dialog[data-form-dialog='docs.link'] input[type=hidden][name='doc_link[target]'][value='OPP-0091']"
    assert_no_broken_text
    assert_empty DocLink.all, "a refused save records nothing"

    post "/documentos/ligar", params: { target: "PROC-0404", kind: "outro", ref: "SRC-0901" }, headers: PAGE
    assert_response :not_found, "a target that names no record has no page to draw the form over — the stale post reads not_found"

    post "/documentos/ligar", params: { target: "OPP-0091", kind: "playbook", ref: PLAYBOOK, watch: "true" }, headers: PAGE
    assert_response :unprocessable_content
    assert_select "dialog#form-dialog[data-form-dialog='docs.link'] [data-form-error], dialog#form-dialog[data-form-dialog='docs.link'] [data-field-error]",
      text: /acompanhar pede um documento do Drive/
    assert_select "dialog#form-dialog[data-form-dialog='docs.link'] [data-field=kind] select option[selected][value='playbook']", { text: "playbook" }, "what was chosen comes back"
    chip = css_select("dialog#form-dialog[data-form-dialog='docs.link'] [data-field=ref] [data-combobox-target=chip][data-value='#{PLAYBOOK}']").sole
    assert_equal PLAYBOOK, chip.at_css("[data-chip-label]").text, "and what was typed comes back as the picker shows it"
    assert_no_match(/doc_link_linked|doc_linked/, response.body, "never the event's name")
  end

  test "links from the form and lands on the record's page with the toast" do
    sign_in
    post "/documentos/ligar", params: { target: "OPP-0091", kind: "one-pager", ref: "SRC-0902", title: "Planta da reforma" }, headers: PAGE

    assert_redirected_to "/portfolio/OPP-0091"
    assert_equal [ "one-pager", "SRC-0902", "Planta da reforma" ], DocLink.sole.values_at(:kind, :ref, :title)
    assert_equal "owner", DocLink.sole.events.sole.presence
  end

  test "opens the Desligar form named for the document it takes off, and unlinks from it" do
    acting_as(:owner) { DocLink.link(target: "OPP-0091", kind: "playbook", ref: PLAYBOOK, title: "Playbook da fornada") }

    sign_in
    get "/documentos/desligar/OPP-0091", params: { ref: PLAYBOOK }
    assert_response :success
    assert_select "dialog#form-dialog[data-form-dialog='docs.unlink']" do
      assert_select "h2", text: "Desligar o documento de OPP-0091: Playbook da fornada"
      assert_select "button[type=submit]", text: /Desligar/
      assert_select "input[type=hidden][name='doc_link[target]'][value='OPP-0091']"
      assert_select "input[type=hidden][name='doc_link[ref]'][value=?]", PLAYBOOK
      assert_select "[data-field]", { count: 0 }, "the form shows what it takes off, no fields to type"
    end
    assert_no_broken_text

    delete "/documentos/desligar", params: { target: "OPP-0091", ref: PLAYBOOK }, headers: PAGE
    assert_redirected_to "/portfolio/OPP-0091"
    assert_empty DocLink.all
  end

  test "round-trips a ref with quotes, slashes and line separators through the page's Desligar, by any form of the code" do
    gnarly = %(a/b "c" d'e\u2028f\u2029g\u0085h/../../x)
    acting_as(:owner) { DocLink.link(target: "PROC-0091", kind: "outro", ref: gnarly) }

    sign_in
    get "/portfolio/processos/proc-91"
    href = css_select("[data-docs-list] a[data-command='doc-unlink']").sole["href"]
    assert_equal gnarly, Rack::Utils.parse_query(URI(href).query).fetch("ref"), "the page's Desligar carries the exact ref"

    get href
    assert_response :success
    hidden = css_select("dialog#form-dialog[data-form-dialog='docs.unlink'] input[type=hidden][name='doc_link[ref]']").sole
    assert_equal gnarly, hidden["value"], "the form carries the exact ref, whatever it holds"
    assert_select "dialog#form-dialog[data-form-dialog='docs.unlink'] h2", text: /Desligar o documento de PROC-0091/
    assert_no_broken_text

    delete "/documentos/desligar", params: { target: "proc-91", ref: gnarly }, headers: PAGE
    assert_redirected_to "/portfolio/processos/PROC-0091"
    assert_empty DocLink.all
    assert_equal gnarly, Event.find_by(action: "doc_unlinked").particulars.dig("before", "ref")
  end

  test "answers a Desligar of a link that is not there with what the owner's face reads" do
    sign_in
    get "/documentos/desligar/OPP-0091", params: { ref: PLAYBOOK }
    assert_response :not_found

    delete "/documentos/desligar", params: { target: "OPP-0091", ref: PLAYBOOK }, headers: PAGE
    assert_response :unprocessable_content
    assert_select "dialog#form-dialog[data-form-dialog='docs.unlink'] [data-form-error]", text: /Um dos registros citados não existe/,
      message: "a stale page's unlink reads the refusal, and takes no record with it"
    assert_no_broken_text
  end

  test "answers the forms and the commands with not_found while the record's extension is off, and for a code that names nothing" do
    acting_as(:owner) { DocLink.link(target: "PROC-0091", kind: "outro", ref: "SRC-0902") }
    acting_as(:owner) { extensions(:processes).turn_off }
    as_token("agente-relay") { delete "/documentos/desligar.json", params: { target: "PROC-0091", ref: "SRC-0902", quote: "pode tirar" }.to_json, headers: token_headers }
    assert_response :unprocessable_content, "an unlink reaches the record no more than a link does (O-05)"
    assert_match(/não é um processo nem uma oportunidade/, response.parsed_body.dig("error", "message"))
    assert_equal 1, DocLink.count
    sign_in

    get "/documentos/ligar/PROC-0091"
    assert_response :not_found
    post "/documentos/ligar", params: { target: "PROC-0091", kind: "outro", ref: "SRC-0901" }, headers: PAGE
    assert_response :not_found

    as_token("agente") { post_json "/documentos/ligar", { target: "PROC-0091", kind: "outro", ref: "SRC-0901", **PROV } }
    assert_response :unprocessable_content, "the command is there; the record is not, while its extension is off"
    assert_match(/não é um processo nem uma oportunidade/, response.parsed_body.dig("error", "message"))

    acting_as(:owner) { extensions(:processes).turn_on }
    sign_in
    get "/documentos/ligar/TASK-0901"
    assert_response :not_found, "a Core record is no target, and has no page under the dialog"
    get "/documentos/ligar/OPP-9999"
    assert_response :not_found
  end

  test "gives a read token the catalog but no write, and an unknown token nothing" do
    as_token("leitura") { post_json "/documentos/ligar", { target: "OPP-0091", kind: "outro", ref: "SRC-0901" } }
    assert_equal "forbidden_presence", response.parsed_body.dig("error", "code")
    assert_empty DocLink.all
  end

  private
    def sign_in
      get dev_session_path
    end

    def as_token(name, &)
      Brain::BearerAuth.with_tokens(TOKENS) do
        reset!
        @token = name
        yield
      end
    end

    # The call, by the JSON face and by MCP, as each voice that is no word of the owner's: refused with these words, and
    # nothing written.
    def assert_kept_from_agents(words)
      record = -> { [ DocLink.order(:id).map(&:attributes), Source.order(:id).map(&:attributes), Event.where.not(eventable_type: "AccessToken").count ] }
      before = record.call

      { "agente" => "gate_required", "agente-relay" => "gate_required", "auto-sync" => "forbidden_presence" }.each do |token, code|
        as_token(token) { yield ->(_action, path, verb, params, **) { public_send(verb, "#{path}.json", params: params.merge(PROV).to_json, headers: token_headers) } }
        assert_refused response.parsed_body, code, words, token
      end
      { write: "gate_required", relay: "gate_required", unattended: "forbidden_presence" }.each do |kind, code|
        tool = ->(action, _path, _verb, params, **more) { @answer = mcp_call(action == "undo" ? "brain_events" : "brain_portfolio", { action:, params: params.merge(PROV, more) }, token: mcp_token(kind)) }
        yield tool
        assert @answer.last
        assert_refused @answer.first, code, words, "mcp #{kind}"
      end

      assert_equal before, record.call, "refused, and something was written"
    end

    def assert_refused(body, code, words, who)
      assert_equal code, body.dig("error", "code"), "#{who}: #{body}"
      assert_match words, body.dig("error", "message"), who if code == "gate_required"
      assert_no_match(/translation missing/i, body.dig("error", "message"))
    end

    def post_json(path, body)
      post "#{path}.json", params: body.to_json, headers: token_headers
    end

    def token_headers
      { "Authorization" => "Bearer #{@token}", "Content-Type" => "application/json" }
    end

    # Presses the toast's Desfazer as its form posts it: the newest event in the path, the earlier ones in `together`.
    def undo_from_toast
      form = css_select("#toasts form[action*='/desfazer']").sole
      together = form.css("input[name='together[]']").map { it["value"] }
      post form["action"], params: (together.any? ? { together: } : {})
    end
end
