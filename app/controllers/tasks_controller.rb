# Tarefas and a task's page (spec/04 §4, E-20, G-10; the owner's picks A of `tarefas` and A of `tarefa`, the latter with
# the timeline of D). Read-only until P3-03 and P3-07 add the writes: Task::Board and Task::Page compute every part, so
# the pages ask no query of their own and the same number for any number of tasks.
class TasksController < ApplicationController
  VIEWS = %w[ quadro lista ].freeze

  # The board or the list (`?vista=lista`), filtered by one card of the KPI strip (`?filtro=atrasadas`).
  def index
    @board = Task::Board.new(filter: params[:filtro])
    @view = params[:vista].presence_in(VIEWS) || VIEWS.first

    @columns = @board.columns
    @kpis = @board.kpis
    @waiting = @board.waiting
    @watching = @board.watching
    @any = @kpis.values.any?(&:positive?) || @watching.any?
  end

  def show
    @page = Task::Page.new(params[:id])
    @task = @page.task
  end
end
