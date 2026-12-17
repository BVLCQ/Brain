# Truncates the write-ahead log after a purge whose own truncation a reader held up (P-14): until it runs, the log may
# still hold old pages of the purged rows. It carries nothing, and tries again while readers keep the log busy.
class Conversation::TruncateLogJob < ApplicationJob
  class Busy < StandardError; end

  queue_as :default

  retry_on Busy, wait: 5.seconds, attempts: 12

  def perform
    raise Busy, "a reader keeps the write-ahead log from being truncated" unless Conversation.truncate_log
  end
end
