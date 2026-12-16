# The first half of "Atualizar agora": the download, its checks and the unpacking (Update::Apply#perform), then the
# detached updater takes over. The job itself is the file Update.job reads, so it outlives the restart.
class Update::ApplyJob < ApplicationJob
  queue_as :default

  def perform
    Update::Apply.new.perform
  end
end
