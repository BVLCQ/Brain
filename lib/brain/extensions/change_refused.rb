module Brain
  module Extensions
    # What `rescue` catches when an extension, asked a question, asked for a change instead (issue 464, spec/11 §5.4): it tried to write, or to
    # do what is the owner's, in person (`forbidden_presence`) or by a yes of his (`gate_required`, which is what every act of his answers to an
    # extension's voice). Those are the faults a page tells him as that. It is looked for in the whole chain of causes, since a template, a
    # queue and an extension's own code each wrap what was raised. Any other fault, an extension that is off among them, stays the error it is.
    module ChangeRefused
      # The database's refusal of a row, and the record's own, which comes before it.
      WRITES = %i[ question_wrote write_outside_command ].freeze

      class << self
        def ===(error)
          chain(error).any? { wrote?(it) || it.is_a?(Brain::Error::ForbiddenPresence) || it.is_a?(Brain::Error::GateRequired) }
        end

        # The refusal to raise for a question that tried to write: the one already raised inside it, of the extension asked there, or a new one.
        def of_a_write(error, extension:)
          if chain(error).any? { wrote?(it) }
            chain(error).find { reason_of(it) == :question_wrote } || Refused.new(:question_wrote, field: "name", extension:)
          end
        end

        private
          def chain(error) = Enumerator.produce(error, &:cause).take_while(&:itself)
          def wrote?(error) = error.is_a?(::ActiveRecord::ReadOnlyError) || reason_of(error).in?(WRITES)
          def reason_of(error) = (error.reason if error.is_a?(Refused))
      end
    end
  end
end
