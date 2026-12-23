# The agents' texts (Brain 2's `note write`, spec/02 §4 Narrative): the daily brief Início shows, the week and the recap.
# Written by an agent, allowed unattended as Brain 2 allowed it at night, stated with its provenance (not a fact, so no
# source is asked). The body is untrusted Markdown, kept exactly as written and escaped where it is shown (E-22). A newer
# text of a kind replaces the older one where it is read; both stay in the history.
class NarrativesController < ApplicationController
  include Formable

  # Brain 2's limit for a note (notes.py: 200 000 characters).
  BODY_LIMIT = 200_000

  command "notes.write", on: :create, kind: :fact, owner_word: "adds a text beside the ones before, which stay", scope: :narrative, ui: false, irreversible: true,
    params: {
      kind: { type: :string, required: true, enum: Narrative::KINDS },
      body: { type: :string, required: true, max: BODY_LIMIT },
      date: { type: :date }
    }.merge(Brain::Commands::Declaration::PROVENANCE),
    example: { kind: "brief", body: "## Hoje\n- Conferir a entrega da farinha com a Sônia-demo", prov: "observado" }

  def create
    given = submitted(:create)
    raise Brain::Error::Validation.new(t("narratives.refusals.body_blank", action: "narrative_written"), field: "body") if given[:body].blank?

    @narrative = Narrative.write(kind: given[:kind], body: given[:body], occurred_on: given[:date].presence&.to_date, **provenance)

    respond_to do |format|
      format.json { render :create, layout: "command", status: :created }
      format.html { redirect_to root_path, status: :see_other, notice: t("narratives.create.done", kind: t(@narrative.kind, scope: "narratives.kinds")) }
    end
  end
end
