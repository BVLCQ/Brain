# Decisões (spec/04 §4, K-03; the owner's pick C of `decisoes`): the list beside the open decision, the newest in force
# unless the address names one. A superseded decision stays, struck through, pointing to what replaced it. Nova decisão
# (n) is the form over the list (P3-10), which has no field for the day it was made, as the pick drew it: an agent gives it (`on`, P4-18); Substituir is Decisions::SupersessionsController's.
class DecisionsController < ApplicationController
  include Formable

  phone_pages :index, :show, :new

  command "decisions.add", on: :create, kind: :fact, phone: %i[ title decided_by project context rationale ], owner_word: :guarded, scope: :decision, ui: true, inverse: "decisions.supersede",
    params: {
      title: { type: :string, required: true, max: 300 },
      decided_by: { type: :strings, input: :combobox, source: :people, max_items: 20 },
      project: { type: :string, code: true, input: :combobox, source: :projects, max: 100 },
      context: { type: :string, max: 2_000, input: :textarea },
      rationale: { type: :string, max: 2_000, input: :textarea },
      on: { type: :string, code: true, max: 100, input: :none, day: :past }
    }.merge(Brain::Commands::Declaration::PROVENANCE),
    example: { title: "Abrir aos domingos só até o meio-dia", decided_by: [ "marina-demo" ], project: "PROJ-91",
      rationale: "O movimento cai depois do almoço", source: "reunião de 14/12" }

  def index
    set_decisions
    @decision = @decisions.find { it.status == "ativa" } || @decisions.first
  end

  def show
    set_decisions
    @decision = @decisions.find { it.id == Codes.parse(params[:id]) } || raise(ActiveRecord::RecordNotFound, "no decision #{params[:id]}")
    render :index
  end

  # Nova decisão (n), the dialog over the list.
  def new
    show_form form_for(:create, url: decisions_path, back: decisions_path)
  end

  def create
    given = submitted(:create)
    @decision = Decision.make(title: given[:title], decided_by: deciders(given[:decided_by]), project: given[:project].presence,
      context: given[:context].presence, rationale: given[:rationale].presence, occurred_on: DueDate.past(given[:on]), **provenance)

    respond_to do |format|
      format.html { redirect_to decision_path(@decision), status: :see_other, notice: t("forms.decisions.add.done", code: @decision.code) }
      format.json { render :create, layout: "command", status: :created }
    end
  end

  private
    def set_decisions
      @decisions = Decision::Log.new.rows
      @held_sources = Original.where(code: @decisions.filter_map { Codes.parse(it.source) }).pluck(:code).to_set
    end

    # Who decided: the people named, or the owner when his voice records it and names no one. An agent alone names them.
    def deciders(named)
      Array(named).presence || (Current.owner_voice? ? [ Person::Resolvable::OWNER_WORD ] : [])
    end

    def render_page(status)
      index
      render :index, status:
    end

    def refused_form(error)
      form_for(:create, url: decisions_path, back: decisions_path, values: submitted(:create)).refused(error)
    end
end
