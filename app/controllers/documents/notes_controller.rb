# The quick note (`n`, Documentos, P3-12b): a text note as an original in the inbox, where everything waits for the
# agent together. The `n` keycap is the note's, not Enviar's (keyboard.md §3: `n` is the page's new). The same note
# twice is one original (E-16), and the answer says so; Desfazer in the toast discards it, as the drop's does. It is
# Documentos' own controller, so its dialog opens over the page itself (Formable's render_page).
class Documents::NotesController < DocumentsController
  include Formable

  command "inbox.note", on: :create, kind: :fact, owner_word: "it only adds an original; the same bytes find the one already stored, and no decision of his is taken back",
    inverse: "events.undo", ui: true, scope: :document,
    params: { text: { type: :string, required: true, input: :textarea } }.merge(Brain::Commands::Declaration::PROVENANCE),
    example: { text: "Forno a lenha custa 18% menos na instalação: conferir com a Sonia-demo antes de fechar." }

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

  private
    def refused_form(error)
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
