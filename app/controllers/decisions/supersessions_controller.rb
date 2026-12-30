# Substituir (the owner's pick C of `decisoes`, spec/04 §5): a decision stops being in force, for a reason the `reason`
# gate asks, replaced by a new decision written here (`title`), by one already recorded (`by`, its code), or by none,
# when it is only retired. It stays in the log, struck through, pointing to what replaced it: a decision is never
# deleted (spec/02 §4). Every presence may supersede (Brain 2 lets the night record decisions); the owner's voice
# answers the gate and records its approval, anyone else gives the reason and its provenance.
#
# The new decision is the owner's when his voice writes it. An agent alone records the new one with `decisions.add`,
# naming who decided, and supersedes `by` it. No list param, so the gate's dialog carries every param back as it bound
# it (#290).
class Decisions::SupersessionsController < ApplicationController
  include Formable

  command "decisions.supersede", on: :create, kind: :fact, owner_word: :guarded, gate: :reason, scope: :supersession, ui: true, inverse: "events.undo",
    params: {
      title: { type: :string, max: 300 },
      rationale: { type: :string, max: 2_000, input: :textarea },
      by: { type: :string, code: true, max: 100, input: :none },
      reason: { type: :string, max: 2_000, input: :none }
    }.merge(Brain::Commands::Declaration::PROVENANCE),
    example: { reason: "a véspera de Natal passou a fechar às 13h", source: "reunião de 14/12" }

  before_action :set_decision

  # Substituir (s), the dialog over the open decision.
  def new
    show_form supersede_form
  end

  def create
    given = submitted(:create)
    raise Brain::Error::Usage.new(t("forms.decisions.supersede.title_or_by"), field: "by") if given[:title].present? && given[:by].present?

    successor = supersede(given)

    respond_to do |format|
      format.html { redirect_to decision_path(successor || @record), status: :see_other, notice: notice_for(successor) }
      format.json { @successor = successor; @record = Decision.includes(:decided_by, :project).find(@record.id); render :create, layout: "command" }
    end
  end

  private
    def set_decision
      @record = Decision.find_by_code!(params[:decision_id])
    end

    def supersede(given)
      reason = given[:reason].to_s.squish

      if given[:title].present?
        raise Brain::Error::Validation.new(t("forms.decisions.supersede.title_by_owner"), field: "title") unless Current.owner_voice?

        @record.supersede_with(title: given[:title], reason:, decided_by: [ Person::Resolvable::OWNER_WORD ], rationale: given[:rationale].presence, **provenance)
      else
        @record.supersede(reason:, by: given[:by].presence, **provenance)
        @record.superseded_by
      end
    end

    def notice_for(successor)
      successor ? t("forms.decisions.supersede.done", code: @record.code, by: successor.code) : t("forms.decisions.supersede.retired", code: @record.code)
    end

    # The decision that leaves, by its title, and what takes its place: the one he typed, one Brain has, or none.
    def gate_plan
      given = submitted(:create)
      by = given[:by].presence && Decision.find_decision(given[:by])
      successor = if given[:title].present? then Gate::Line.say("forms.decisions.supersede.gate.by_new", title: given[:title])
      elsif by then Gate::Line.say("forms.decisions.supersede.gate.by", code: Gate::Line.id(by.code), title: by.title)
      else Gate::Line.say("forms.decisions.supersede.gate.by_none")
      end

      Gate::Plan.new(lines: [ Gate::Line.say("forms.decisions.supersede.gate.leaves", code: Gate::Line.id(@record.code), title: @record.title), successor,
        (Gate::Line.say("forms.decisions.supersede.gate.rationale", rationale: given[:rationale]) if given[:title].present? && given[:rationale].present?) ].compact)
    end

    def supersede_form(values: {})
      form_for(:create, url: decision_supersession_path(@record), back: decision_path(@record), values:, title_values: { code: @record.code })
    end

    def render_page(status)
      @decisions = Decision::Log.new.rows
      @held_sources = Original.where(code: @decisions.filter_map { Codes.parse(it.source) }).pluck(:code).to_set
      @decision = @decisions.find { it.id == @record.code }
      render "decisions/index", status:
    end

    def refused_form(error)
      @record || set_decision # a refusal of the params comes before it is loaded (Commandable)
      supersede_form(values: submitted(:create)).refused(error)
    end
end
