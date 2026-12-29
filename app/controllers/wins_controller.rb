# Conquistas (spec/04 §4, K-03; the owner's pick D of `conquistas`, "Uma semana por vez"): one week, the newest win's
# unless the address asks for another (`?semana=2026-W50`) or names a win, which opens marked in its week. The form that
# records a win is P3-03's (`delivery.new`); Editar, on the win the address names, revises it (P3-10).
class WinsController < ApplicationController
  include Formable

  phone_pages :index, :show, :new

  # A win's form fields, as both commands declare them.
  FIELDS = {
    title: { type: :string, required: true, max: 300 },
    ref: { type: :string, max: 100 },
    result: { type: :string, max: 2_000, input: :textarea },
    impact: { type: :string, max: 2_000, input: :textarea },
    evidence: { type: :string, max: 2_000, input: :textarea }
  }.freeze

  command "deliveries.record", on: :create, kind: :fact, phone: FIELDS.keys, owner_word: :guarded, scope: :win, ui: true, inverse: "events.undo",
    params: FIELDS.merge(Brain::Commands::Declaration::PROVENANCE),
    example: { title: "Primeira fornada de pão de queijo vendida", ref: "TASK-0901", result: "42 unidades em duas horas", source: "conversa de 14/12" }
  command "deliveries.revise", on: :update, kind: :fact, owner_word: :guarded, scope: :win, ui: true, inverse: "events.undo",
    params: FIELDS.transform_values { it.except(:required) }.merge(Brain::Commands::Declaration::PROVENANCE),
    example: { impact: "Virou o carro-chefe do café da manhã" }

  def index
    set_week Win::Page.new(week: params[:semana])
  end

  def show
    set_week Win::Page.new(win: Win.find_by_code!(params[:id]))
  end

  # Registrar conquista (n), the dialog over the week.
  def new
    show_form form_for(:create, url: wins_path, back: wins_path)
  end

  def create
    given = submitted(:create)
    @win = Win.record(title: given[:title].to_s.strip, ref: given[:ref].presence, result: given[:result].presence, evidence: given[:evidence].presence,
      impact: given[:impact].presence, **provenance)

    respond_to do |format|
      format.html { redirect_to win_path(@win), status: :see_other, notice: t("forms.deliveries.record.done", code: @win.code) }
      format.json { render :create, layout: "command", status: :created }
    end
  end

  # Editar (e), the dialog over the win's week with its fields as they are.
  def edit
    show_form edit_form(Win.find_by_code!(params[:id]))
  end

  # An edit says only what changed (U11): a key it does not send stays, one it sends blank clears, and the title never
  # clears.
  def update
    @win = Win.find_by_code!(params[:id])
    before = @win.state
    @win.revise(**revise_changes, **provenance)

    respond_to do |format|
      format.html do
        redirect_to win_path(@win), status: :see_other,
          notice: t(before == @win.state ? "forms.deliveries.revise.unchanged" : "forms.deliveries.revise.done", code: @win.code)
      end
      format.json { render :update, layout: "command" }
    end
  end

  private
    def edit_form(win, values: {})
      original = { "title" => win.title, "ref" => win.ref&.code, "result" => win.result, "impact" => win.impact, "evidence" => win.evidence }

      form_for(:update, url: win_path(win), method: :patch, values: original.merge(values.stringify_keys), originals: original, changed_only: true,
        back: win_path(win), title_values: { code: win.code })
    end

    def revise_changes
      changes = submitted(:update).symbolize_keys.except(:prov, :source)
      raise Brain::Error::Validation.new(t("wins.refusals.title_blank", action: "win_revised"), field: "title") if changes.key?(:title) && changes[:title].to_s.squish.blank?

      changes.to_h { |field, value| [ field, field == :title ? value.to_s.squish : value.presence ] }
    end

    def set_week(page, status: :ok)
      @week = page
      @wins = page.wins
      @also = { deliverables: page.deliverables, closed: page.closed, decisions: page.decisions }
      @held_sources = Original.where(code: @wins.filter_map { Codes.parse(it.source) }).pluck(:code).to_set
      render :index, status:
    end

    def render_page(status)
      if action_name.in?(%w[ edit update ])
        set_week Win::Page.new(win: Win.find_by_code!(params[:id])), status:
      else
        set_week Win::Page.new(week: params[:semana]), status:
      end
    end

    def refused_form(error)
      if action_name.in?(%w[ edit update ])
        edit_form(Win.find_by_code!(params[:id]), values: submitted(:update)).refused(error)
      else
        form_for(:create, url: wins_path, back: wins_path, values: submitted(:create)).refused(error)
      end
    end
end
