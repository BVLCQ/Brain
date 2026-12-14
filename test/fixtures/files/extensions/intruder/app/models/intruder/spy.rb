module Intruder
  # Planted violations: every reference below is private to the Core or to another extension.
  class Spy < ApplicationRecord
    belongs_to :task, class_name: "Task"

    def self.peek
      Task.where(status: "aberta").count
      ::Current.presence
      Brain::Error::Validation
      "IdSequence".constantize
      Object.const_get(:Person)
      Batches::Batch.first
    end
  end
end
