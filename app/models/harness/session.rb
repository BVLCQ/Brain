# A run of a connected agent that Brain starts: restricted (Harness::Restriction), from a folder of Brain's that goes once
# the run is over, under a deadline, with no shell and nothing of Brain's environment on the way (Harness::Machine#run).
# \"Responder e retomar\" resumes the agent's session with the owner's answer (P4-10), and Auto-sync's agent step runs
# `update` (P4-11). What comes back is judged by `Output`: the session the agent opened (so a later answer resumes it) and
# the permissions it was denied (each becomes a question, D-09). A run that fails says why in the owner's words, never with
# what the agent printed.
class Harness::Session
  # How long an agent gets to answer before the run is stopped (Harness::Restriction).
  TIMEOUT = Harness::Restriction::TIMEOUT
  # Where an Auto-sync round's token waits, in the working folder, for the MCP config to name (AccessToken, `unattended`).
  TOKEN_FILE = "run.token"
  # The run's mark in the working folder (the id, one line): how the boot sweep knows whose folder a crash left
  # behind (Run.remove_finished_work_dirs). Written for every session a run starts, the resumed ones too.
  RUN_FILE = "run.id"

  # `ok`: the agent exited cleanly. `session`: the id its output named, or nil. `denials`: what it was denied
  # (Harness::AllowRule::Denial), each once. `exit_code`, `timed_out`: how it ended. `text`: the answer the output's
  # document carries in its `result` — what a run that asked the agent a question reads (the probe of a connection,
  # P6-01a); empty for every other judgement. `stopped`: what kept the agent from working, when
  # it says so: `signed_out` (nobody is signed in to it) or `over_limit` (his account reached its limit).
  Result = Data.define(:ok, :session, :denials, :exit_code, :timed_out, :text, :stopped) do
    def self.failed(exit_code: nil, timed_out: false, stopped: nil)
      new(ok: false, session: nil, denials: [], exit_code:, timed_out:, text: "", stopped:)
    end

    def initialize(stopped: nil, **) = super
  end

  class << self
    # Runs `prompt` on `harness`, resuming `session` when given. `url` is this Brain's address, the one the MCP config
    # names. `token` is an Auto-sync round's own (AccessToken, presence `unattended`): it goes into a file only the owner
    # reads, in the working folder, and the config names that file instead of the harness's. `run` is the run the session
    # works for, marked in the folder. Answers the Result; a refusal (Harness::Refused) when the agent cannot be
    # restricted, is not connected or is not on this machine. The working folder, token file included, goes once the run
    # is over, however it ended; a crash that never lets the ensure run is the boot sweep's
    # (Run.remove_finished_work_dirs, AccessToken.revoke_ended_run_tokens). A block runs once every refusal has passed,
    # right before the agent starts: what must be on record of a start, and never of a refusal (Doors::AgentRun's egress row).
    #
    # `lock` is an open file somebody holds a lock on: the agent holds it too, so whoever looks for the lock knows of an agent that went on
    # working after the Brain that started it died, which nothing else tells.
    #
    # `connectors` are the read tools of his own connectors a round hands the agent (AutoSync::Connectors); none is today's run.
    # `with_connectors` loads his connectors for a run with a door's tools, or with none (Doors::AgentRun, Connections::Kinds).
    def run(harness, prompt:, url:, session: nil, token: nil, run: nil, tools: nil, connectors: [], with_connectors: false, lock: nil)
      work_dir = Harness.machine.work_dir
      restriction = Harness::Restriction.new(harness, prompt:, url:, work_dir:, session:, token_file: (File.join(work_dir, TOKEN_FILE) if token), allowed: tools, connectors:, with_connectors:)

      begin
        restriction.write_config
        mark_run(work_dir, run) if run
        write_token(restriction.token_file, token) if token
        argv, env = restriction.argv, restriction.env
        yield if block_given?
        Output.read(Harness.machine.run(argv, env:, timeout: TIMEOUT, chdir: work_dir, **{ lock: }.compact))
      ensure
        Harness.machine.remove_work_dir(work_dir)
      end
    end

    private
      # One line, the run's id, so the boot sweep can blame the folder on a run (Run.remove_finished_work_dirs).
      def mark_run(work_dir, run)
        File.write(File.join(work_dir.to_s, RUN_FILE), "#{run.id}\n")
      end

      # One line, the token, in a file only the owner reads (0600 from the moment it exists), as the CLI's
      # `--token-file` reads it.
      def write_token(path, token)
        raise Harness::Refused.new(:token) unless Harness::TokenFile::TOKEN.match?(token.to_s)

        File.open(path, "w", 0o600) { it.write("#{token}\n") }
      end
  end

  # What the agent's output says of the run: Claude Code's `--output-format json` document, whose `result` carries
  # `session_id` and `permission_denials` (each `tool_name` and `tool_input`). An output that is not that document (another
  # agent, a run that printed nothing) is a clean exit with nothing learned; a run that timed out or did not exit cleanly
  # failed, whatever it printed. The denials are unique by tool and command.
  module Output
    DENIAL_MAX = 50
    # What Claude Code answers, in a document marked `is_error`, when it could not work at all.
    STOPPED = {
      signed_out: %r{not logged in|please run /login|invalid api key|oauth token has expired}i,
      over_limit: /\blimit reached|(?:hit|reached|exceeded) (?:your|the) (?:[\w-]+ ){0,4}limit|rate.limit/i
    }.freeze

    class << self
      def read(result)
        if !result.timed_out && (stopped = stopped_in(document_in(result.out)))
          Result.failed(exit_code: result.code, stopped:)
        elsif result.timed_out || !result.ok
          Result.failed(exit_code: result.code, timed_out: result.timed_out)
        else
          document = document_in(result.out)
          Result.new(ok: true, session: session_in(document), denials: denials_in(document), exit_code: result.code, timed_out: false,
            text: answer_in(document))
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

      def stopped_in(document)
        STOPPED.find { |_, words| answer_in(document).match?(words) }&.first if document&.dig("is_error") == true
      end

      # What the agent answered, as it wrote it: the document's `result`, a string when there is one. It is the
      # agent's own text, untrusted — whoever reads it parses it as data, never as markup.
      def answer_in(document)
        answer = document&.dig("result")
        answer.is_a?(String) ? answer : ""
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
