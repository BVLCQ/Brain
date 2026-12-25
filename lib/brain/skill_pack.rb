# frozen_string_literal: true

require "yaml"

module Brain
  # The skills, from one source (F-07, spec/03 §5): the Markdown files under `app/mcp/`, which the MCP server serves as
  # prompts and resources and `brain skill install` writes into an agent's skill folder. Neither copies them, so the two
  # cannot drift.
  #
  # - `prompts/<name>.md`: one per kept Brain 2 skill, a frontmatter (`name`, `description`, and `argument` when it takes
  #   the owner's request) and the body, which names tool actions (`brain_tasks.open`), never a command line (L-07).
  # - `rules.md`: what every prompt follows, appended to each full prompt and said once in the installed skill.
  # - `skill.md`: the head of the installed skill's SKILL.md, with `{{servidor}}` and `{{comando}}` where the MCP server's
  #   name and the CLI's command go (B-10: `brain3` while Brain 2 holds `brain`), which the installer fills in.
  # - `resources/templates/extraction/<kind>.md`: what an artifact holds, by kind (`brain://templates/extraction/<kind>`).
  #
  # Stdlib only: bin/brain loads it without Rails. Every file is read as UTF-8 whatever the locale says (an agent may run
  # the CLI with none).
  module SkillPack
    ROOT = File.expand_path("../../app/mcp", __dir__)

    NAME = /\A[a-z][a-z0-9-]{0,39}\z/
    FRONTMATTER = /\A---\n(.*?)\n---\n(.*)\z/m
    EXTRACTION_KINDS = %w[ reuniao documento nota conector ].freeze

    class Invalid < StandardError; end

    # One prompt: its name, what it is for, what its argument holds (nil when it takes none), and its body.
    Prompt = Data.define(:name, :description, :argument, :body) do
      # A pointer stands for a Brain 2 skill whose work moved to a screen: its body is one line.
      def pointer? = body.strip.lines.size == 1
    end

    module_function

    def prompts
      Dir.glob(File.join(ROOT, "prompts", "*.md")).sort.map { prompt(it) }
    end

    def find(name)
      prompts.find { it.name == name }
    end

    def rules
      read("rules.md")
    end

    def skill_head
      read("skill.md")
    end

    # The extraction templates, by kind.
    def extraction_templates
      EXTRACTION_KINDS.to_h { [ it, read(File.join("resources", "templates", "extraction", "#{it}.md")) ] }
    end

    # What a prompt says when served: its body, then the rules every full prompt follows.
    def text(prompt)
      prompt.pointer? ? prompt.body : "#{prompt.body.rstrip}\n\n#{rules}"
    end

    def prompt(path)
      parse(read_file(path.to_s), name: File.basename(path.to_s, ".md"), label: path.to_s.delete_prefix("#{ROOT}/"))
    end

    # A prompt from its text, once read: a package's is judged and parsed from the bytes read once, never from its path
    # again (Brain::Extensions::Declarative::Package). `meta` reads the frontmatter.
    def parse(text, name:, label: "#{name}.md", meta: ->(yaml) { YAML.safe_load(yaml) })
      match = FRONTMATTER.match(text) or raise Invalid, "#{label} has no frontmatter"
      fields = meta.call(match[1])
      raise Invalid, "#{label}: the frontmatter is not a map" unless fields.is_a?(Hash)

      description, argument = fields.values_at("description", "argument")
      raise Invalid, "#{label}: the name must be the file's own, in lowercase" unless NAME.match?(name) && fields["name"] == name
      raise Invalid, "#{label}: no description" unless description.is_a?(String) && !description.strip.empty?
      raise Invalid, "#{label}: the argument is a sentence" unless argument.nil? || (argument.is_a?(String) && !argument.strip.empty?)
      raise Invalid, "#{label}: only name, description and argument" unless (fields.keys - %w[ name description argument ]).empty?

      Prompt.new(name:, description:, argument:, body: match[2].strip + "\n")
    end

    def read(relative)
      read_file(File.join(ROOT, relative))
    end

    def read_file(path)
      File.read(path, encoding: Encoding::UTF_8).then do |text|
        raise Invalid, "#{path.delete_prefix("#{ROOT}/")} is not UTF-8" unless text.valid_encoding?

        text.delete("\r")
      end
    end
  end
end
