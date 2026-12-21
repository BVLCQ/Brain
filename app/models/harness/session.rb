# A run of a connected agent that Brain starts: restricted (Harness::Restriction), from a folder of Brain's that goes once
# the run is over, under a deadline, with no shell and nothing of Brain's environment on the way (Harness::Machine#run).
# \"Responder e retomar\" resumes the agent's session with the owner's answer (P4-10), and Auto-sync's agent step runs
# `update` (P4-11). What comes back is judged by `Output`: the session the agent opened (so a later answer resumes it) and
# the permissions it was denied (each becomes a question, D-09). A run that fails says why in the owner's words, never with
# what the agent printed.
class Harness::Session
  # How long an agent gets to answer before the run is stopped (Harness::Restriction).
  TIMEOUT = Harness::Restriction::TIMEOUT

  # `ok`: the agent exited cleanly. `session`: the id its output named, or nil. `denials`: what it was denied
  # (Harness::AllowRule::Denial), each once. `exit_code`, `timed_out`: how it ended.
  Result = Data.define(:ok, :session, :denials, :exit_code, :timed_out) do
    def self.failed(exit_code: nil, timed_out: false) = new(ok: false, session: nil, denials: [], exit_code:, timed_out:)
  end

  class << self
    # Runs `prompt` on `harness`, resuming `session` when given. `url` is this Brain's address, the one the MCP config
    # names. Answers the Result; a refusal (Harness::Refused) when the agent cannot be restricted, is not connected or is
    # not on this machine. The working folder goes once the run is over, however it ended.
    def run(harness, prompt:, url:, session: nil)
      work_dir = Harness.machine.work_dir
      restriction = Harness::Restriction.new(harness, prompt:, url:, work_dir:, session:)

      begin
        restriction.write_config
        Output.read(Harness.machine.run(restriction.argv, env: restriction.env, timeout: TIMEOUT, chdir: work_dir))
      ensure
        Harness.machine.remove_work_dir(work_dir)
      end
    end
  end

  # What the agent's output says of the run: Claude Code's `--output-format json` document, whose `result` carries
  # `session_id` and `permission_denials` (each `tool_name` and `tool_input`). An output that is not that document (another
  # agent, a run that printed nothing) is a clean exit with nothing learned; a run that timed out or did not exit cleanly
  # failed, whatever it printed. The denials are unique by tool and command.
  module Output
    DENIAL_MAX = 50

    class << self
      def read(result)
        if result.timed_out || !result.ok
          Result.failed(exit_code: result.code, timed_out: result.timed_out)
        else
          document = document_in(result.out)
          Result.new(ok: true, session: session_in(document), denials: denials_in(document), exit_code: result.code, timed_out: false)
        end
      end

      private
        # The document, whole (pretty-printed) or as the line that carries it among others.
        def document_in(out)
          text = out.to_s
          return nil unless text.valid_encoding?

          [ text, *text.lines ].filter_map { parse(it) }.find { it.is_a?(Hash) && it["type"] == "result" }
        end

        def parse(text)
          JSON.parse(text)
        rescue JSON::ParserError
          nil
        end

        def session_in(document)
          session = document&.dig("session_id")
          session if session.is_a?(String) && Harness::Restriction::SESSION.match?(session)
        end

        def denials_in(document)
          Array(document&.dig("permission_denials")).first(DENIAL_MAX).filter_map do |denial|
            tool = denial&.dig("tool_name")
            next unless readable?(tool)

            input = denial["tool_input"]
            Harness::AllowRule::Denial.new(tool:, detail: (input["command"] if readable?(input.is_a?(Hash) && input["command"])))
          end.uniq { [ it.tool, it.detail ] }
        end

        # A tool's name or a command Brain reads whole: text, within the rule's length, with no control character.
        def readable?(text)
          text.is_a?(String) && text.present? && text.length <= Harness::AllowRule::MAX_LENGTH && !text.match?(Harness::AllowRule::UNPRINTABLE)
        end
    end
  end
end
