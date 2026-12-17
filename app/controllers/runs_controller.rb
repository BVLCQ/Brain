# A live job's page (E-12, U3): the run's steps resolving in place, which the owner may leave and come back to at any
# moment. Its JSON face is how an agent follows a run it started.
class RunsController < ApplicationController
  command "runs.show", on: :show, kind: :read, example: {}, ui: true

  def show
    @run = Run.includes(:steps).find(params[:id])

    respond_to do |format|
      format.html
      format.json { render :show, layout: "command" }
    end
  end
end
