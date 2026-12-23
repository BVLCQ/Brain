# Writes the search index again, whole, after a restore's switch (Search.rebuild): about three seconds for a thousand tasks, in
# short batches. Run twice, it leaves the same.
class Search::RebuildJob < ApplicationJob
  queue_as :background

  def perform
    Search.rebuild
  end
end
