# One row per code sequence (`TASK`, `GOAL`, `PROJ-3` for that project's deliverables), bumped inside the creating
# transaction. A number leaves the sequence for good once that transaction commits: dropping, merging or deleting the
# record never gives it back (C-04), and only the undo of a removal puts the same record on it again. The bump is
# bookkeeping of the create, whose own event records it.
class IdSequence < ApplicationRecord
  class << self
    def next_code(sequence)
      Codes.make(sequence, next_number(sequence))
    end

    # A record keeps a code it already has (the importer's Brain 2 codes, C-04); numbering continues after it.
    def claim(code)
      sequence, number = Codes.split(code) || raise(ArgumentError, "not a code: #{code.inspect}")

      transaction do
        row = find_or_create_by!(prefix: sequence)
        row.update!(last_number: number) if number > row.last_number
      end
    end

    private
      def next_number(sequence)
        raise ArgumentError, "unknown code sequence: #{sequence.inspect}" unless Codes.sequence?(sequence)

        transaction do
          find_or_create_by!(prefix: sequence).increment!(:last_number, touch: true).last_number
        end
      end
  end
end
