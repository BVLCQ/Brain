# frozen_string_literal: true

module Brain
  module Cli
    # A refusal the CLI gives before, or instead of, Brain's own answer (spec/03 §2): an F-06 code or one of the CLI's,
    # and a PT-BR message that never carries a secret. bin/brain prints it in the envelope's shape and exits with its code.
    #
    # Plain Ruby, no Rails: bin/brain loads it with the standard library alone.
    class Failure < StandardError
      # F-06's codes take the exit code spec/03 §2 gives them (Brain::Error's `exit_code`, which a test holds equal). The
      # rest are the CLI's own: who to be (no token Brain accepts, or one kept where others can read it), Brain not
      # reached, an answer that is not the envelope, and a part of the CLI that is not there yet.
      EXIT_CODES = {
        "usage" => 1,
        "ambiguous" => 2,
        "duplicate_suspected" => 2,
        "not_found" => 3,
        "validation" => 4,
        "forbidden_presence" => 4,
        "gate_required" => 4,
        "door_closed" => 4,
        "too_many_requests" => 9,
        "unauthorized" => 5,
        "insecure_credentials" => 5,
        "unreachable" => 6,
        "unexpected" => 7,
        "unavailable" => 8
      }.freeze

      # The CLI's codes beyond F-06's table: never sent by a command, only by the CLI (and `unauthorized`, by Brain's
      # authentication, which is outside F-06 because it says who to be).
      OWN_CODES = %w[ unauthorized insecure_credentials unreachable unexpected unavailable ].freeze

      # A code this CLI does not know (a newer Brain's) is a failure all the same.
      UNKNOWN_EXIT = 1

      attr_reader :code

      def self.exit_code_for(code)
        EXIT_CODES.fetch(code.to_s, UNKNOWN_EXIT)
      end

      def initialize(code, message)
        @code = code.to_s
        super(message)
      end

      def exit_code
        self.class.exit_code_for(code)
      end

      def to_envelope
        { "ok" => false, "error" => { "code" => code, "message" => message } }
      end
    end
  end
end
