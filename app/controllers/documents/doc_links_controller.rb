# The links between a document and a process or an opportunity (K-02, P3-11c, Brain 2's `doc link`/`doc unlink`): the
# Core's commands (`docs.link`, `docs.unlink`) over the Core's DocLink, on both faces. The JSON face answers the agents
# (any ref: a URL, a Drive id, an original's code); the owner's Arquivos › Ligar opens the form over the record's page —
# an extension's, read through the page registry as ExtensionCommandsController draws a form under its dialog — with the
# picker over the inbox's and the processed originals. A link's undo is unlinking it, and an unlink's is linking it
# again (DocLink's acts), so the toast's Desfazer offers itself after either.
class Documents::DocLinksController < ApplicationController
  include Formable

  LINK = {
    target: { type: :string, required: true, max: 200, input: :hidden },
    kind: { type: :string, enum: DocLink::KINDS, default: "playbook", input: :select },
    ref: { type: :string, required: true, max: DocLink::REF_MAX, input: :combobox, source: :originals },
    title: { type: :string, max: 300 },
    watch: { type: :boolean, input: :select, choices: %w[ false true ] }
  }.merge(Brain::Commands::Declaration::PROVENANCE).freeze
  UNLINK = {
    target: { type: :string, required: true, max: 200, input: :hidden },
    ref: { type: :string, required: true, max: DocLink::REF_MAX, input: :hidden }
  }.merge(Brain::Commands::Declaration::PROVENANCE).freeze

  command "docs.link", on: :create, kind: :fact, owner_word: :guarded, scope: :doc_link, ui: true, inverse: "events.undo",
    params: LINK, example: { target: "PROC-0091", kind: "playbook", ref: "https://docs.google.com/document/d/1AbCdEfGhI/edit", title: "O manual do forno" }
  command "docs.unlink", on: :destroy, kind: :fact, owner_word: :guarded, scope: :doc_link, ui: true, inverse: "events.undo",
    params: UNLINK, example: { target: "PROC-0091", ref: "https://docs.google.com/document/d/1AbCdEfGhI/edit" }

  def new
    show_form form_for(:create, url: documents_doc_link_path, values: { "target" => form_target },
      title_values: { target: form_target }, back: record_path(form_target.to_s))
  end

  def create
    given = submitted(:create)
    @link = DocLink.link(**given.slice(:target, :kind, :ref, :title).symbolize_keys,
      watch: ActiveModel::Type::Boolean.new.cast(given[:watch]), **provenance)

    respond_to do |format|
      format.html { redirect_to record_path(@link.target_code), status: :see_other, notice: linked_line }
      format.json { render :create, layout: "command", status: :created, locals: { summary: linked_line } }
    end
  end

  def edit
    link = find_link
    show_form form_for(:destroy, url: documents_doc_unlink_path, method: :delete,
      values: { "target" => link.target_code, "ref" => link.ref },
      back: record_path(link.target_code),
      title_values: { target: link.target_code, doc: link.label })
  end

  def destroy
    given = submitted(:destroy)
    link = find_link(given[:target], given[:ref])
    doc, code = link.label.truncate(DocLink::TOAST_MAX), link.target_code
    link.unlink(**provenance)

    respond_to do |format|
      format.html { redirect_to record_path(code), status: :see_other, notice: t("documents.doc_links.unlinked", doc:, code:) }
      format.json { render :destroy, layout: "command", locals: { summary: t("documents.doc_links.unlinked", doc:, code:), target: code, ref: link.ref } }
    end
  end

  private
    # The toast's Desfazer takes back the link's own event, whose inverse brings its source back or takes it off (#71).
    def undo_event_ids
      Event.where(id: super, eventable_type: DocLink.polymorphic_name).ids
    end

    # What the link did, naming the one it took the place of, which nothing else on the page would say.
    def linked_line
      if (left = @link.replaced)
        t("documents.doc_links.linked_over", code: @link.target_code, doc: DocLink.name_of(left), kind: t(left[:kind], scope: "documents.doc_kinds"))
      else
        t("documents.doc_links.linked", code: @link.target_code)
      end
    end

    # The record the form opens for, in its canonical form, from the one source its face reads (pitfall 1): the GET's
    # own path segment (a HEAD's too, which is routed like it), else the body's scope.
    def form_target
      raw = query_only? ? params[:target] : params.dig(:doc_link, :target)
      code = raw.presence
      code && (Brain::Extensions.code(code) || code)
    end

    # The link the unlink names: by the record's canonical code and any spelling that is certainly the document's. The log
    # keeps this refusal's message, so it never quotes the document's address or name.
    def find_link(target = form_target, ref = params[:ref])
      code = Brain::Extensions.code(target.to_s)
      raise ActiveRecord::RecordNotFound, "no record or document to unlink" unless code && ref.present?

      DocLink.standing(code, ref) || raise(ActiveRecord::RecordNotFound, "no such link on #{code}")
    end

    # The record's page the form opens over and lands back on: the extension's first page holds its records at
    # `path/<code>` (spec/11 §4). Nothing while the code names no extension record, or while its extension is off (O-05).
    def record_path(code)
      parsed = Codes.parse(code) or raise ActiveRecord::RecordNotFound, "no record #{code.inspect}"
      entry = Brain::Extensions.registry.record_type_with_prefix(Codes.split(parsed).first)
      root = entry && Brain::Extensions.slots(:page).find { it.extension == entry.extension }&.attributes&.dig(:path)
      raise ActiveRecord::RecordNotFound, "no page for #{parsed}" unless root && Brain::Extensions.on?(entry.extension)

      "#{root}/#{parsed}"
    end

    # The page under the dialog: the record's, as ExtensionPagesController shows it (the Core draws the header, the
    # extension's template the body), so a direct visit and a refused post read the same.
    def render_page(status)
      path = record_path(form_target.to_s)
      @page = ExtensionPage.find(path)
      raise ActiveRecord::RecordNotFound, "no page at #{path}" unless @page&.on?

      @model = @page.model
      raise ActiveRecord::RecordNotFound, "no record #{@page.id} on #{path}" if @page.id && @model.nil?

      render "extension_pages/show", status:
    end

    def new_form(values: {})
      form_for(:create, url: documents_doc_link_path, values:, title_values: { target: form_target },
        back: record_path(form_target.to_s))
    end

    # What the owner gets back on a refusal: the same form over the record's page, with what he typed and the refusal
    # beside its field (pitfall 9: in his words, never the event's name).
    def refused_form(error)
      if action_name.in?(%w[ edit destroy ])
        form_for(:destroy, url: documents_doc_unlink_path, method: :delete, values: submitted(:destroy),
          back: record_path(form_target.to_s), title_values: { target: form_target.to_s, doc: DocLink.one_line(submitted(:destroy)[:ref]) }).refused(error)
      else
        new_form(values: submitted(:create)).refused(error)
      end
    end
end
