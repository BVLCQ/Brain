# Brain's MCP server in one agent's config file (F-09, spec/07 §6): registered, removed, and read back for "testar
# agora" and the daily drift check. The server is `brain3` until the switch (B-10), so Brain 2's `brain` entry stays
# where it is, byte for byte.
#
# The rest of the file is kept. Where the format has comments (TOML, YAML), Brain's entry sits in a marked block;
# JSON has none, so the entry is the `brain3` server itself, and it is Brain's when it reads this harness's token file.
# Nothing is written when:
#
# - the file does not parse, or holds the servers in a shape Brain does not edit;
# - a `brain3` server that is not Brain's is already there;
# - the file changed while Brain was writing it (an agent that is open rewrites its own config);
# - what Brain would write does not read back as the file before plus Brain's server alone.
#
# The states:
#
# - `:present`: Brain's server, as Brain writes it now;
# - `:changed`: Brain's server, edited since or pointing at another address;
# - `:missing`: no `brain3` server;
# - `:foreign`: a `brain3` server that is not Brain's.
class Harness::Registration
  NAME = Brain::Constants::MCP_SERVER_NAME
  FORMATS = { json: "Json", toml: "Toml", yaml: "Yaml" }.freeze

  attr_reader :path

  def initialize(format:, path:, home:)
    @format = self.class.const_get(FORMATS.fetch(format.to_sym))
    @path, @home = path, home
  end

  def state(server)
    about_path { @format.state(text(@home.read(path)), server) }
  end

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

  # :removed, :missing, or :foreign when the `brain3` server there is not Brain's and is left alone. A file left empty
  # is removed.
  def unregister(server)
    about_path do
      was = @home.read(path)
      case state = @format.state(text(was), server)
      when :missing, :foreign then state
      else
        rest = @format.without(text(was), server)
        rest.strip.empty? ? @home.delete(path, was:) : @home.write(path, rest, was:)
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
