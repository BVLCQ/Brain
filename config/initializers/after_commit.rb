# What runs once a change is committed (the search index, a live update, a job asked for, the memory's sync, a moved file
# leaving its place) never fails the change: it is recorded by then, and a caller told that it failed does it again
# (apps/brain #109: on a full disk the index failed after the row, and pressing again recorded the same decision twice).
# Rails raises such a failure to whoever committed, and leaves out what was still to run. Here, the one place for every
# record and every `after_commit` block, it goes to the log and the rest runs.
#
# The callbacks of one record still go together, so one that must not take the record's others with it wraps itself in
# `AfterCommit.contain` too.
module AfterCommit
  def self.contain(what)
    yield
  rescue StandardError => error
    # The classes and never the messages, which may have a path or a text of the owner's.
    Rails.logger&.error("After the commit, #{what} (#{causes(error).join(", ")}): the change is recorded")
    Rails.error.report(error, handled: true, context: { after_commit: what })
    nil
  end

  def self.causes(error)
    error ? [ error.class.name, *causes(error.cause) ].uniq : []
  end

  module Record
    def committed!(should_run_callbacks: true)
      AfterCommit.contain("#{self.class.name} ##{id}") { super(should_run_callbacks:) }
    end
  end

  module Block
    def after_commit
      AfterCommit.contain("a block") { super() }
    end
  end
end

ActiveSupport.on_load(:active_record) do
  require "active_record/connection_adapters/abstract/transaction"

  prepend AfterCommit::Record
  ActiveRecord::ConnectionAdapters::Transaction::Callback.prepend AfterCommit::Block
end
