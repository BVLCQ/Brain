# Conquistas (spec/04 §4, K-03; the owner's pick D of `conquistas`, "Uma semana por vez"): one week, the newest win's
# unless the address asks for another (`?semana=2026-W50`) or names a win, which opens marked in its week. Read-only
# until P3-10 adds Registrar.
class WinsController < ApplicationController
  def index
    set_week Win::Page.new(week: params[:semana])
  end

  def show
    set_week Win::Page.new(win: Win.find_by_code!(params[:id]))
  end

  private
    def set_week(page)
      @week = page
      @wins = page.wins
      @also = { deliverables: page.deliverables, closed: page.closed, decisions: page.decisions }
      @held_sources = Original.where(code: @wins.filter_map { Codes.parse(it.source) }).pluck(:code).to_set
      render :index
    end
end
