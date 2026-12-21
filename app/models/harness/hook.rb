# The recall hook Conectar installs where the agent has one (spec/05 §5, H-05; spec/07 §6 step 4; ADR-0023): the script
# Brain writes once in its own folder, and the entry that runs it in the agent's settings, named by the agent
# (Harness::Agent#hook_event). In this task the agent is Claude Code, whose `UserPromptSubmit` hook the matrix proved
# live (P0-06) and Brain 2's own hook covered; the others declare their own when each is verified.
#
# - **The script** (Script, `config/brain/hooks/recall.sh`): shell and curl, installed at `~/.config/brain/hooks/recall.sh`,
#   0700, beside the tokens' `agents` folder. It holds no secret and no address: the entry gives it both, in its
#   environment, and the token reaches curl through a pipe, so it is in no argument and no process list.
# - **The entry** (Settings): in the agent's settings file (`settings.json`, in the home or in the config folder), under
#   `hooks.<event>`, a command hook whose command names this Brain's address, this harness's token file and the script,
#   with a timeout of the agent's own above the script's bound. An entry is this harness's when it names this harness's
#   token file; one that runs Brain's script for another harness is not foreign, it coexists (ADR-0023 item 9).
# - **The rest of the file is kept**, parsed and written back by the one library, as the registration edits a JSON
#   config (ADR-0016 item 3); nothing is written when the file does not parse or holds `hooks` in a shape Brain does
#   not edit. Removing Brain's entry prunes the group and the keys it emptied, so a file Brain never wrote comes back
#   byte for byte.
class Harness::Hook
  # The script Brain ships, and where Conectar writes it in the home: Brain's own folder, beside the tokens'.
  SCRIPT = Rails.root.join("config/brain/hooks/recall.sh")
  FOLDER = %w[ .config brain hooks ].freeze

  # The seconds the agent's own mechanism gives the command: above the script's own bound (BRAIN_HOOK_TIMEOUT's 5), so
  # the script's silence is what a slow Brain meets, never the agent's timeout error.
  TIMEOUT = 10

  attr_reader :harness, :home, :url, :token_file

  # `home` is the Harness::Home Conectar works in; `url` is this Brain's address, as the Conectar that runs was given.
  def initialize(harness, home:, url:)
    @harness, @home, @url = harness, home, url
    @agent = harness.agent
    @token_file = Harness::TokenFile.new(slug: harness.slug, home:).path
  end

  # Conectar's step: the script, then the entry; each finds its work done when run again. Answers [:written|:unchanged
  # for the script, the same for the entry].
  def install
    [ script.install, settings.register(self) ]
  end

  # Desconectar: the script first, then the entry. The script is Brain's own file, in Brain's own folder, so it goes
  # whatever the agent's settings do (as the token file does), unless another connected harness still runs it (a
  # second account of the same agent shares it). Answers [:removed|:missing for the script, nil when it stays, then the
  # same for the entry]; the entry's refusal raises, and the part is kept.
  def uninstall
    shared = Harness.where(hook_installed: true).where.not(id: harness.id).exists?
    [ (script.remove unless shared), settings.unregister(self) ]
  end

  def script
    @script ||= Script.new(home:)
  end

  def settings
    @settings ||= Settings.new(path: @agent.settings_path(home:, config_dir: harness.config_dir), home:, event: @agent.hook_event)
  end

  # The hook object, as the agent's settings hold it (Claude Code: a command hook with a timeout of its own).
  def entry
    { "type" => "command", "command" => command, "timeout" => TIMEOUT }
  end

  # The address and the token file in the command's environment, the script by its path: nothing of them is a secret,
  # and the token itself is never here.
  def command
    "BRAIN_HOOK_URL=#{escaped(url)} BRAIN_HOOK_TOKEN_FILE=#{escaped(token_file)} #{escaped(script.path)}"
  end

  # Whether an entry is one Brain wrote for this harness, even if it changed since: it names this harness's token file,
  # a file only Brain makes, as the registration judges its own entry (ADR-0016 item 3).
  def ours?(entry)
    entry.is_a?(Hash) && entry["command"].is_a?(String) &&
      (entry["command"].include?(escaped(token_file)) || entry["command"].include?(token_file))
  end

  private
    def escaped(text)
      Shellwords.escape(text.to_s)
    end

  # The script, in Brain's own folder of the home. It is Brain's file, whatever it holds now: Conectar writes it again
  # over a changed one (which Saúde had shown), Desconectar takes it away, and its folder with it once empty.
  class Script
    MODE = 0o700

    attr_reader :path

    def initialize(home:)
      @home = home
      @path = File.join(home.root, *FOLDER, SCRIPT.basename.to_s)
    end

    # :missing, :present (as Brain ships it), or :changed (edited by hand: drift Saúde words, and Conectar writes again).
    def state
      if (bytes = @home.read(path)).nil? then :missing
      elsif bytes == content then :present
      else :changed
      end
    end

    # :written, or :unchanged when it is already as Brain ships it, with its mode.
    def install
      if state == :present && @home.mode(path) == MODE
        :unchanged
      else
        write(content)
        :written
      end
    end

    # :removed, or :missing when there is none; the folder goes with it once empty, never one above it.
    def remove
      if @home.read(path).nil?
        :missing
      else
        @home.delete(path, was: @home.read(path))
        @home.delete_empty_folder(File.dirname(path))
        :removed
      end
    rescue Harness::Refused => refused
      raise Harness::Refused.new(:hook_script, path: refused.path)
    end

    private
      def content
        SCRIPT.read.b
      end

      def write(content)
        @home.write(path, content, was: @home.read(path), mode: MODE)
      rescue Harness::Refused => refused
        raise Harness::Refused.new(:hook_script, path: refused.path)
      end
  end

  # The agent's settings file, where its hooks live: under `hooks`, the event's list of groups, each a `hooks` array of
  # hook objects. Brain adds one group holding its entry alone, and judges an entry its own by the token file it names.
  # The rest of the document is kept as it parsed, in its order, written back as the agents write it (two spaces).
  class Settings
    NAME = "hooks"

    attr_reader :path

    def initialize(path:, home:, event:)
      @path, @home, @event = path, home, event
    end

    # :present (Brain's entry, as Brain writes it now), :changed (this harness's, edited since), or :missing.
    def state(hook)
      ours = entries(parse(read)).select { hook.ours?(it) }
      if ours.empty? then :missing
      elsif ours.include?(hook.entry) then :present
      else :changed
      end
    end

    # :written, or :unchanged when the entry is already as Brain writes it now. A changed one goes, with its group
    # once it is empty, and the new one takes its place at the end of the event's groups.
    def register(hook)
      was = read
      text = parse(was)
      return :unchanged if entries(text).any? { hook.ours?(it) && it == hook.entry }

      @home.write(path, generate(with_entry(prune(without_ours(text, hook)), hook)), was:)
      :written
    end

    # :removed, or :missing when there is none of this harness's. A group left empty goes, and so do the keys Brain's
    # entry may have been alone in.
    def unregister(hook)
      was = read
      text = parse(was)
      return :missing unless entries(text).any? { hook.ours?(it) }

      @home.write(path, generate(prune(without_ours(text, hook))), was:)
      :removed
    end

    private
      def read
        @home.read(path)
      end

      def parse(bytes)
        text = bytes.to_s.dup.force_encoding(Encoding::UTF_8)
        raise Harness::Refused.new(:unparseable, path:) unless text.valid_encoding?

        data = text.strip.empty? ? {} : JSON.parse(text)
        raise Harness::Refused.new(:unsupported, path:) unless data.is_a?(Hash)

        check(data)
        data
      rescue JSON::ParserError, JSON::NestingError
        raise Harness::Refused.new(:unparseable, path:)
      end

      def generate(data)
        JSON.pretty_generate(data).concat("\n")
      rescue JSON::GeneratorError
        raise Harness::Refused.new(:unsupported, path:)
      end

      # Brain edits `hooks` only as an object of events, each a list of groups, each a group with a list of hooks (a
      # group may carry a `matcher` and more beside, which stay as they are). Anything else is the owner's to edit.
      def check(data)
        hooks = data[NAME]
        return if hooks.nil?

        raise Harness::Refused.new(:unsupported, path:) unless hooks.is_a?(Hash)
        return if hooks[@event].nil?
        raise Harness::Refused.new(:unsupported, path:) unless hooks[@event].is_a?(Array) &&
          hooks[@event].all? { |group| group.is_a?(Hash) && (group[NAME].nil? || group[NAME].is_a?(Array)) }
      end

      def with_entry(data, hook)
        hooks = data[NAME] ||= {}
        (hooks[@event] ||= []) << { NAME => [ hook.entry ] }
        data
      end

      def without_ours(data, hook)
        groups_of(data).each { |group| group[NAME] = group[NAME].reject { hook.ours?(it) } unless group[NAME].nil? }
        data
      end

      # The groups without Brain's entry go, and so does an event left with none, and `hooks` left with no event.
      def prune(data)
        hooks = data[NAME]
        return data unless hooks.is_a?(Hash)

        hooks[@event] = groups_of(data).reject { |group| group[NAME].is_a?(Array) && group[NAME].empty? } if hooks[@event]
        hooks.delete(@event) if hooks[@event].is_a?(Array) && hooks[@event].empty?
        data.delete(NAME) if hooks.empty?
        data
      end

      # Every hook object under the event, Brain's and the owner's.
      def entries(data)
        groups_of(data).flat_map { |group| group[NAME].is_a?(Array) ? group[NAME] : [] }
      end

      def groups_of(data)
        Array(data.dig(NAME, @event))
      end
  end
end
