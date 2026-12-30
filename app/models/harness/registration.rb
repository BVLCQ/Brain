# Brain's MCP server in one agent's config file (F-09, spec/07 §6): registered, removed, and read back for "testar
# agora" and the daily drift check. The server is `brain3` until the switch (B-10), so Brain 2's `brain` entry stays
# where it is, byte for byte; which name it has now, the server it is asked about says (Harness::Named). The switch itself
# takes Brain 2's entry out and gives Brain's the other name in one write (`rewrite`, P9-03b).
#
# The rest of the file is kept. Where the format has comments (TOML, YAML), Brain's entry sits in a marked block;
# JSON has none, so the entry is the server of that name itself, and it is Brain's when it reads this harness's token file.
# Nothing is written when:
#
# - the file does not parse, or holds the servers in a shape Brain does not edit;
# - a server of that name that is not Brain's is already there;
# - the file changed while Brain was writing it (an agent that is open rewrites its own config);
# - the format's own check fails: YAML must read back as the owner's file with only Brain's server changed, TOML's
#   block must hold Brain's table alone, JSON must be a document JSON can write back (ADR-0016 items 3 to 5).
#
# The states:
#
# - `:present`: Brain's server, as Brain writes it now;
# - `:changed`: Brain's server for this harness (it reads this harness's token file), edited since or pointing at
#   another address;
# - `:missing`: no server of that name;
# - `:foreign`: a server of that name that is not this harness's: the owner's, or another harness's block in the same file.
class Harness::Registration
  FORMATS = { json: "Json", toml: "Toml", yaml: "Yaml" }.freeze

  attr_reader :path

  def initialize(format:, path:, home:)
    @format = self.class.const_get(FORMATS.fetch(format.to_sym))
    @path, @home = path, home
  end

  def state(server)
    states([ server ]).first
  end

  # The same for each of these, in one reading of the file.
  def states(servers)
    about_path { text(@home.read(path)).then { |text| servers.map { @format.state(text, it) } } }
  end

  # What the block makes of the file's text, given it and its format, in one write. Nothing is written when it is the same text.
  def rewrite
    about_path do
      was = @home.read(path)
      now = yield text(was), @format
      @home.write(path, now, was:) unless now == text(was)
    end
  end

  # What the block answers of the file's text, with nothing written.
  def reading
    about_path { yield text(@home.read(path)), @format }
  end

  # Whether he closed the file to writing. A write goes by its folder and would pass over that, so the switch asks first.
  def read_only? = @home.mode(path).then { it.present? && it & 0o200 == 0 }

  # :written, or :unchanged when Brain's server is already as it writes it now.
  def register(server)
    about_path do
      was = @home.read(path)
      case @format.state(text(was), server)
      when :present then :unchanged
      when :foreign then raise Harness::Refused.new(:foreign)
      else
        @home.write(path, @format.with(text(was), server), was:)
        :written
      end
    end
  end

  # :removed, :missing, or :foreign when the server of that name there is not Brain's and is left alone. The file itself is
  # never deleted, even when Brain's server was all it held: Brain cannot tell a file it made from one the owner had
  # (pitfall 19).
  def unregister(server)
    about_path do
      was = @home.read(path)
      case state = @format.state(text(was), server)
      when :missing, :foreign then state
      else
        @home.write(path, @format.without(text(was), server), was:)
        :removed
      end
    end
  end

  private
    # A refusal names the file it is about.
    def about_path
      yield
    rescue Harness::Refused => refused
      raise refused.path ? refused : Harness::Refused.new(refused.reason, path:)
    end

    def text(bytes)
      text = bytes.to_s.dup.force_encoding(Encoding::UTF_8)
      raise Harness::Refused.new(:unparseable, path:) unless text.valid_encoding?

      text
    end
end
