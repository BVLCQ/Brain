# Runs a live job's steps (Run#execute_now). Shallow: the run holds its lock, its journal and the voices it speaks with.
class Run::ExecutionJob < ApplicationJob
  queue_as :default

  def perform(run)
    run.execute_now
    Services::Watch.after(run)
  end
end
