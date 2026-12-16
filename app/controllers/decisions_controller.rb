# Decisões (spec/04 §4, K-03; the owner's pick C of `decisoes`): the list beside the open decision, the newest in force
# unless the address names one. A superseded decision stays, struck through, pointing to what replaced it. Read-only
# until P3-10 adds new and supersede.
class DecisionsController < ApplicationController
  def index
    set_decisions
    @decision = @decisions.find { it.status == "ativa" } || @decisions.first
  end

  def show
    set_decisions
    @decision = @decisions.find { it.id == Codes.parse(params[:id]) } || raise(ActiveRecord::RecordNotFound, "no decision #{params[:id]}")
    render :index
  end

  private
    def set_decisions
      @decisions = Decision::Log.new.rows
      @held_sources = Original.where(code: @decisions.filter_map { Codes.parse(it.source) }).pluck(:code).to_set
    end
end
