# A record the memory banks hold a document of (Memory::Corpus): each committed change asks for a debounced sync, so a
# burst of writes is sent once (spec/05 §2). With memory off, nothing is asked.
module Memorable
  extend ActiveSupport::Concern

  included do
    after_commit :remember_later
  end

  # The record's own index comes after this one.
  def remember_later
    AfterCommit.contain("the memory of #{self.class.name} ##{id}") { Memory::Sync.request_later }
  end
end
