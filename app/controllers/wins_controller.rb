# Conquistas (spec/04 §4, K-03; the owner's pick D of `conquistas`, "Uma semana por vez"): one week, the newest win's
# unless the address asks for another (`?semana=2026-W50`) or names a win, which opens marked in its week. The form that
# records a win is P3-03's (`delivery.new`); revising one is P3-10's.
class WinsController < ApplicationController
  include Formable

  command "deliveries.record", on: :create, kind: :fact, scope: :win, ui: true, irreversible: true,
    params: {
      title: { type: :string, required: true, max: 300 },
      ref: { type: :string, max: 100 },
      result: { type: :string, max: 2_000, input: :textarea },
      impact: { type: :string, max: 2_000, input: :textarea },
      evidence: { type: :string, max: 2_000, input: :textarea }
    }.merge(Brain::Commands::Declaration::PROVENANCE),
    example: { title: "Primeira fornada de pão de queijo vendida", ref: "TASK-0901", result: "42 unidades em duas horas", source: "conversa de 14/12" }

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

  private
    def set_week(page, status: :ok)
      @week = page
      @wins = page.wins
      @also = { deliverables: page.deliverables, closed: page.closed, decisions: page.decisions }
      @held_sources = Original.where(code: @wins.filter_map { Codes.parse(it.source) }).pluck(:code).to_set
      render :index, status:
    end

    def render_page(status)
      set_week Win::Page.new(week: params[:semana]), status:
    end

    def refused_form(error)
      form_for(:create, url: wins_path, back: wins_path, values: submitted(:create)).refused(error)
    end
end
