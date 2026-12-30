# The quick note (`n`, Documentos, P3-12b): a text note as an original in the inbox, where everything waits for the
# agent together. The `n` keycap is the note's, not Enviar's (keyboard.md §3: `n` is the page's new). The same note
# twice is one original (E-16), and the answer says so; Desfazer in the toast discards it, as the drop's does. It is
# Documentos' own controller, so its dialog opens over the page itself (Formable's render_page).
#
# Editar a nota (`e`, on the note's own page, P3-16c) writes it again while no agent has read it (Original::NoteEditable). The form carries
# the version it opened with, so a save over a text he did not see is refused, with what he typed kept.
class Documents::NotesController < DocumentsController
  include Formable

  phone_pages :new

  command "inbox.note", on: :create, kind: :fact, phone: %i[ text ], owner_word: "it only adds an original; the same bytes find the one already stored, and no decision of his is taken back",
    inverse: "events.undo", ui: true, scope: :document,
    params: { text: { type: :string, required: true, input: :textarea } }.merge(Brain::Commands::Declaration::PROVENANCE),
    example: { text: "Forno a lenha custa 18% menos na instalação: conferir com a Sonia-demo antes de fechar." }

  command "inbox.note_update", on: :update, kind: :owner_act, inverse: "events.undo", ui: true, scope: :document,
    params: { text: { type: :string, required: true, input: :textarea, cut: false }, read_version: { type: :string, code: true, max: 64, input: :hidden } }.merge(Brain::Commands::Declaration::PROVENANCE),
    example: { text: "Forno a lenha custa 18% menos na instalação, com a chaminé: conferir com a Sonia-demo antes de fechar." }

  # Nota rápida (n), the dialog over Documentos.
  def new
    show_form form_for(:create, url: documents_notes_path, back: documents_path)
  end

  def create
    @original = Original.note(text: submitted(:create)[:text], **provenance)

    respond_to do |format|
      format.html { redirect_to documents_path, status: :see_other, notice: note_line }
      format.json { render "documents/status", layout: "command", locals: { summary: note_line } }
    end
  end

  def edit
    if (locked = edited_note.note_locked)
      redirect_to document_path(edited_note.code), status: :see_other,
        alert: Form::Definition.owner_words(Original.refusal(:note_edited, locked, code: edited_note.code).message)
    else
      show_form edit_form("text" => edited_note.note_shown, "read_version" => edited_note.note_version)
    end
  end

  def update
    @original = edited_note
    given = submitted(:update)
    said = @original.edit_note(text: given[:text], read_version: given[:read_version], **provenance) ? "done" : "unchanged"

    respond_to do |format|
      format.html { redirect_to document_path(@original.code), status: :see_other, notice: t("forms.inbox.note_update.#{said}", code: @original.code) }
      format.json { render "documents/status", layout: "command", locals: { summary: t("forms.inbox.note_update.#{said}", code: @original.code) } }
    end
  end

  private
    # The note the address names, or nil on Nota rápida's own addresses. A text the schema refuses is refused before the action runs.
    def edited_note
      @edited_note ||= Original.find_by_code!(request.path_parameters[:document_id]) if request.path_parameters[:document_id]
    end

    def edit_form(values)
      code = edited_note.code
      form_for(:update, url: document_note_path(code), method: :patch, back: document_path(code), now: document_path(code), values:, title_values: { code: })
    end

    # The form is over the note's own page, and Nota rápida over Documentos.
    def render_page(status)
      return super unless edited_note

      load_reading(edited_note.code, tab: "original")
      render "documents/show", status:
    end

    def refused_form(error)
      return edit_form(submitted(:update)).refused(error) if edited_note

      form_for(:create, url: documents_notes_path, back: documents_path, values: submitted(:create)).refused(error)
    end

    def note_line
      if @original.previously_new_record?
        t("documents.notes.created", code: @original.code)
      else
        t("documents.notes.existing", code: @original.code)
      end
    end
end
