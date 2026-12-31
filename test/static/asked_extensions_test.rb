require "test_helper"

# The Core calls an extension's code in two ways only (issue 464, spec/11 §5.4): it asks a question that changes nothing (Brain::Extensions.asking,
# and `drawing` for a template), or it runs an act (`run`, `serving`, `acting_as`). So every place where the Core turns a name into a class, or
# names an official's class, is inside the block of one of them, or is below with the reason it is not; and so is every call on a class
# that is held under one of the names in HOLDERS. A class held under another name, handed from one method to another, is not seen.
class AskedExtensionsStaticTest < ActiveSupport::TestCase
  WAYS = %i[ asking drawing acting_as run serving ].freeze
  # Whose they are: another object's `run` or `asking` is no way. `Brain2::Import.asking` hands over to `Brain::Extensions.asking`, as an `asking` of a file's own does.
  EXTENSIONS = %w[ Brain::Extensions ::Brain::Extensions ].freeze
  HANDS_OVER = "Brain2::Import".freeze
  OWN_ASKING = /def asking = Brain::Extensions\.asking\(/
  # The names an extension's class is held under, as a method, a variable or an instance's, and what Ruby answers of any class. `present?` is
  # not among them: it asks the class whether it is empty.
  HOLDERS = %w[ importer with_class giver contract ].freeze
  OF_THE_CLASS = %i[ ! nil? respond_to? name ].freeze
  TO_A_CLASS = %i[ constantize safe_constantize const_get ].freeze
  OFFICIALS = Rails.root.glob("extensions/*/extension.yml").map { it.dirname.basename.to_s.camelize }.freeze

  # What a record's class answers about undoing its events is asked while Atividade is drawn, in his voice, by Eventable's own methods. An extension
  # that wrote its own would be the one asked.
  UNDO_HOOKS = %w[ act_of undo_held_up undo_leaves_out refuse_undo_of undone_through undone_at beside_actions apart_actions part_actions processed_since? ].freeze

  # Each file with calls outside the ways: how many, and why.
  CORE = "the Core's own classes, by name".freeze
  READ = "a record type's table, read by Active Record alone: nothing the extension wrote runs".freeze
  HELD = "the class is only held here".freeze
  KNOWN = {
    "app/helpers/activities_helper.rb" => [ 1, "an event's class says where it is undone (Eventable's own methods)" ],
    "app/models/backup/restore/plan.rb" => [ 1, CORE ],
    "app/models/brain2/history.rb" => [ 1, READ ],
    "app/models/brain2/import.rb" => [ 2, "#{HELD}: its questions go by Brain2::Import.asking, and `bring` is the import he said yes to. #{READ}" ],
    "app/models/brain2/tally.rb" => [ 1, READ ],
    "app/models/demo_content.rb" => [ 4, "the demo's records, made by the records' own methods as the bakery's owner or its agent" ],
    "app/models/demo_content/scale/around.rb" => [ 2, "the generated records of `demo:scale`, made as the demo's are" ],
    "app/models/event.rb" => [ 1, "what a record's class declared of an event (Eventable's own methods)" ],
    "app/models/event/undoable.rb" => [ 9, "an undo is the owner's act, or the agent's that did it: his voice is right, and each inverse judges it. The rest is what a class declared (UNDO_HOOKS)" ],
    "app/models/extension/snapshot.rb" => [ 2, CORE ],
    "app/models/extension_command.rb" => [ 1, "#{HELD}: `call` and `plan` serve it, and `form_values` asks it" ],
    "app/models/harness/registration.rb" => [ 1, CORE ],
    "app/models/health/support_bundle.rb" => [ 1, CORE ],
    "app/models/jump_menu.rb" => [ 1, READ ],
    "app/models/memory/provider.rb" => [ 1, "#{HELD}: each call of the contract is asked or acted, by its name" ],
    "app/models/memory/question.rb" => [ 1, CORE ],
    "app/models/memory/record_leg.rb" => [ 1, CORE ],
    "app/models/phone/reach.rb" => [ 1, CORE ],
    "app/models/phone/way.rb" => [ 1, "#{HELD}: `reading` asks it, and `turn_on` and `turn_off` act as the extension" ],
    "app/models/search.rb" => [ 2, "the Core's own classes, and whether a record type is Searchable" ],
    "app/models/win.rb" => [ 1, CORE ],
    "app/mcp/brain_mcp/read_tools.rb" => [ 16, "the portfolio's tools: `call` asks their readers in the voice of the tool's extension" ],
    "lib/brain/cli/credentials.rb" => [ 1, "a flag of File's" ],
    "lib/brain/extensions.rb" => [ 1, "`import` runs an entry as the import he said yes to" ],
    "lib/brain/extensions/loader.rb" => [ 1, "an engine registers its points as Brain starts: nobody asked for anything" ],
    "lib/brain/extensions/own_door.rb" => [ 1, READ ]
  }.freeze

  test "calls an extension's code only by a question or an act" do
    found = files.to_h { [ it.relative_path_from(Rails.root).to_s, calls_in(it.read) ] }.reject { |_, lines| lines.empty? }

    assert_equal KNOWN.transform_values(&:first), found.transform_values(&:size),
      "Wrap the call in Brain::Extensions.asking (a question), or in a command's `run` (an act). Where they are:\n#{found.map { |file, lines| "#{file}: #{lines.join(", ")}" }.join("\n")}"
  end

  # Each file with a call on a held class outside the ways.
  HELD_CALLS = {
    "app/models/brain2/import.rb" => [ 1, "`bring`, the import he said yes to" ],
    "app/models/brain2/tally.rb" => [ 3, "an `importer` there is a registry's entry, no class" ]
  }.freeze

  test "calls a class it holds only by a question or an act" do
    found = files.to_h { [ it.relative_path_from(Rails.root).to_s, held_calls_in(it.read) ] }.reject { |_, lines| lines.empty? }

    assert_equal HELD_CALLS.transform_values(&:first), found.transform_values(&:size),
      "Where they are:\n#{found.map { |file, lines| "#{file}: #{lines.join(", ")}" }.join("\n")}"
  end

  test "draws a template that is not the Core's in one place" do
    drawn = Rails.root.glob("app/{views,helpers,controllers}/**/*.{erb,rb,jbuilder}").select { |file| file.read.match?(/render[ (]\s*\(?template:(?!\s*(?:\S+ \? )?["'])/) }

    assert_equal %w[ app/helpers/extension_parts_helper.rb ], drawn.map { it.relative_path_from(Rails.root).to_s }
  end

  test "leaves the hooks of an undo to the Core in every official" do
    written = Rails.root.glob("extensions/*/{app,lib}/**/*.rb").select { |file| file.read.match?(/def (?:self\.)?(?:#{Regexp.union(UNDO_HOOKS)})|\belsewhere: ->/) }

    assert_empty written.map { it.relative_path_from(Rails.root).to_s }
  end

  test "sees a call that is outside, and none that is inside" do
    { "entry.attributes[:with].constantize.call" => 1, "with&.safe_constantize&.call(id)" => 1, "Object.const_get(name).call" => 1, "Opportunities::Row.new(record)" => 1,
      "names.map(&:constantize)" => 1, "Brain::Extensions.asking(name) { names.map(&:constantize) }" => 0,
      "Brain::Extensions.asking(name) { with.constantize.call }" => 0, "Brain::Extensions.acting_as(name) { Brain::Extensions.run(key) { with.constantize.call } }" => 0,
      "with = entry.with.constantize\nBrain::Extensions.asking(name) { with.call }" => 1, "asked = asking(name, with.constantize)" => 1 }
      .each { |code, count| assert_equal count, calls_in(code).size, code }
  end

  test "takes for a way only the block of Brain::Extensions, and sees a call on a class that is held" do
    { "runner.run { with.constantize.call }" => 1, "asking { with.constantize.call }" => 1, "Object.asking(name) { with.constantize.call }" => 1,
      "::Brain::Extensions.run(key) { with.constantize.call }" => 0, "Brain2::Import.asking { with.constantize.call }" => 0, "Brain2::Import.run { with.constantize.call }" => 1,
      "def asking = Brain::Extensions.asking(name) { yield with }\nasking { with.constantize.call }" => 0 }
      .each { |code, count| assert_equal count, calls_in(code).size, code }

    { "importer.look(folder)" => 1, "self.class.importer.look(folder)" => 1, "with_class&.call(params)" => 1, "giver(name)&.turn_off" => 1, "@contract.public_send(name)" => 1,
      "importer = entry\nimporter.bring(folder)" => 1, "giver(name).then { it.title }" => 1, "with_class.respond_to?(:plan)" => 0, "Brain2::Import.importer.present?" => 1, "!!giver(name)" => 0,
      "Brain::Extensions.serving(entry) { with_class.call(params) }" => 0, "work.run { with_class.call(params) }" => 1 }
      .each { |code, count| assert_equal count, held_calls_in(code).size, code }
  end

  private
    def files = Rails.root.glob("{app,lib,config}/**/*.{rb,rake,erb,jbuilder}").sort

    def calls_in(source) = read(source).lines
    def held_calls_in(source) = read(source).held

    def read(source)
      source = Erubi::Engine.new(source).src if source.include?("<%")
      own = source.include?("module Brain\n") && source.include?("def answering(name") ? WAYS : [ (:asking if source.match?(OWN_ASKING)) ].compact
      Calls.new(own).tap { Prism.parse(source).value.accept(it) }
    end

    class Calls < Prism::Visitor
      attr_reader :lines, :held

      # `own` are the ways this file calls with no receiver.
      def initialize(own) = (@own, @lines, @held, @inside = own, [], [], 0)

      def visit_call_node(node)
        lines << node.location.start_line if TO_A_CLASS.include?(node.name) && @inside.zero?
        held << node.location.start_line if holder?(node.receiver) && !OF_THE_CLASS.include?(node.name) && @inside.zero?
        return super unless way?(node) && node.block.is_a?(Prism::BlockNode)

        [ node.receiver, node.arguments ].compact.each { it.accept(self) }
        @inside += 1
        node.block.accept(self)
        @inside -= 1
      end

      # `map(&:constantize)`.
      def visit_block_argument_node(node)
        lines << node.location.start_line if node.expression.is_a?(Prism::SymbolNode) && TO_A_CLASS.include?(node.expression.unescaped.to_sym) && @inside.zero?
        super
      end

      def visit_constant_path_node(node)
        root = node.full_name.split("::").first
        lines << node.location.start_line if OFFICIALS.include?(root) && @inside.zero?
      rescue Prism::ConstantPathNode::DynamicPartsInConstantPathError
        super
      end

      private
        def way?(node)
          return false unless WAYS.include?(node.name)

          case node.receiver
          when nil then @own.include?(node.name)
          when Prism::ConstantPathNode then EXTENSIONS.include?(node.receiver.full_name) || (node.name == :asking && node.receiver.full_name == HANDS_OVER)
          end
        end

        def holder?(node)
          case node
          when Prism::CallNode, Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode then HOLDERS.include?(node.name.to_s.delete_prefix("@"))
          end
        end
    end
end
