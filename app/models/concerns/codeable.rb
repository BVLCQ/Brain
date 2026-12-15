# A record known by its code (`TASK-0146`): assigned from its IdSequence when created, never changed, used in its URL
# (`/tarefas/TASK-0146`), and found from any accepted form, legacy ones included (C-04).
module Codeable
  extend ActiveSupport::Concern

  included do
    class_attribute :code_prefix, instance_writer: false

    attr_readonly :code

    before_validation :normalize_code, on: :create, if: :code?
    validate :code_in_own_sequence, on: :create, if: :code?
    before_create :assign_code
  end

  class_methods do
    def find_by_code!(value)
      find_by!(code: Codes.parse(value))
    end
  end

  def to_param
    code if persisted?
  end

  # The sequence this record is numbered in. A deliverable overrides it with its project's code (`PROJ-3`).
  def code_sequence
    code_prefix
  end

  # The number in its sequence, the order its siblings are listed in: `PROJ-3.10` comes after `PROJ-3.9`.
  def code_number
    Codes.split(code)&.last
  end

  private
    def normalize_code
      self.code = Codes.parse(code) || code
    end

    def code_in_own_sequence
      errors.add(:code, :invalid) unless Codes.split(code)&.first == code_sequence
    end

    def assign_code
      if code?
        IdSequence.claim(code)
      else
        self.code = IdSequence.next_code(code_sequence)
      end
    end
end
