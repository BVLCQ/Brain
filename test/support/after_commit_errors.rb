# A failure after a commit fails no change (config/initializers/after_commit.rb), so a test would pass over a bug in a
# callback without a word. Here each one is kept, and a test that did not ask for it (#take_after_commit_errors) fails.
module AfterCommitErrors
  KEPT = Queue.new

  module Subscriber
    def self.report(error, context:, **)
      KEPT << error if context[:after_commit]
    end
  end

  def before_setup
    KEPT.clear
    super
  end

  def after_teardown
    super
    left = take_after_commit_errors
    assert_empty left.map { "#{it.class}: #{it.message}\n#{it.backtrace&.first(5)&.join("\n")}" }, "failed after a commit, and only the log said so"
  end

  # What failed after a commit since the test began, which the test then answers for.
  def take_after_commit_errors
    Array.new(KEPT.size) { KEPT.pop }
  end
end

Rails.error.subscribe(AfterCommitErrors::Subscriber)
