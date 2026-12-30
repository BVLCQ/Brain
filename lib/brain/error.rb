module Brain
  # Every refusal has one shape (F-06): a code, its HTTP status and the CLI's exit code (spec/03 §2), a PT-BR
  # message, and the code's extra fields (`field`, `candidates`, `candidates_total`, `review_url`, `review_code`).
  class Error < StandardError
    class_attribute :code, :status, :exit_code, instance_writer: false

    attr_reader :details

    def self.for(code)
      CODES.fetch(code.to_s)
    end

    def initialize(message = nil, **details)
      @details = details
      super(message || (I18n.t(code, scope: "brain.errors") if code))
    end

    def to_h
      { code:, message:, **details.compact }
    end

    class Usage < Error
      self.code, self.status, self.exit_code = "usage", 400, 1
    end

    class Ambiguous < Error
      self.code, self.status, self.exit_code = "ambiguous", 409, 2
    end

    class DuplicateSuspected < Error
      self.code, self.status, self.exit_code = "duplicate_suspected", 409, 2
    end

    class NotFound < Error
      self.code, self.status, self.exit_code = "not_found", 404, 3
    end

    class Validation < Error
      self.code, self.status, self.exit_code = "validation", 422, 4
    end

    # The disk refused the write (Commandable#answering_a_refusing_disk). To a caller it is a refusal like any other,
    # except that he is told to look before he repeats it when some of it may be recorded.
    class DiskRefused < Validation
      def initialize(message = nil, maybe_recorded: false)
        super(message || I18n.t(maybe_recorded ? "brain.errors.disk_maybe_recorded" : "brain.errors.disk_refused"))
      end
    end

    class ForbiddenPresence < Error
      self.code, self.status, self.exit_code = "forbidden_presence", 403, 4
    end

    class GateRequired < Error
      self.code, self.status, self.exit_code = "gate_required", 403, 4
    end

    class DoorClosed < Error
      self.code, self.status, self.exit_code = "door_closed", 403, 4
    end

    # The token called too often (Paced). Nothing of the request was done, and `retry_after` says in how many seconds to call again.
    class TooManyRequests < Error
      self.code, self.status, self.exit_code = "too_many_requests", 429, 9
    end

    CODES = [ Usage, Ambiguous, DuplicateSuspected, NotFound, Validation, ForbiddenPresence, GateRequired, DoorClosed, TooManyRequests ]
      .index_by(&:code).freeze
  end
end
