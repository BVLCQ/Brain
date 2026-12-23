# Writes again the entries that take these people's names, after a rename, a merge or its undo (issue #112): their tasks, their
# decisions, and their own. A job, so the command does not hold the lock for somebody with thousands of tasks; until it ends,
# Search::Standing counts what is left, and the day's repair writes it should this never run.
class Search::NamesJob < ApplicationJob
  self.enqueue_after_transaction_commit = true

  def perform(*people)
    Search.write_names(people)
  end
end
