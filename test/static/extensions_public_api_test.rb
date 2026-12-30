require "test_helper"

# Official extensions use the public extension API only (N-02, spec/11 §5.1). Their code never names a Core constant
# (a model, a concern, `Current`, `Codes`, `Brain::` outside `Brain::Extensions`), never another extension's
# namespace, and never reaches around the rule (`constantize`, `const_get`, `send`, `class_eval`…). An extension's own
# tests may set up Core records, so its test/ folder is not scanned.
class ExtensionsPublicApiTest < ActiveSupport::TestCase
  OFFICIAL = Rails.root.join("extensions")
  FIXTURES = Rails.root.join("test/fixtures/files/extensions")
  EXTENSIONS = %w[ .rb .rake .erb .jbuilder ]

  PUBLIC_API = %w[ Brain Extensions ]
  ESCAPES = %i[ const_get constantize safe_constantize send __send__ instance_variable_get instance_variable_set eval
    instance_eval class_eval module_eval binding method instance_method ]
  REFLECTION = %w[ ObjectSpace ]
  # Public methods of Brain::Extensions only the Core calls: an extension acting as another would pass that one's
  # exports and ownership checks under its name (P1-17, spec/11 §5.4).
  CORE_ONLY = %i[ acting_as asking drawing serving speaking_for command_caller authorize_write load_official registry= ]
  # SQL of its own would read and write any table past the one writer (R5).
  SQL = %i[ connection lease_connection with_connection connection_pool execute exec_query select_all find_by_sql ]

  test "finds no private reference in the official extensions" do
    offences = offences_under(OFFICIAL)

    assert_empty offences, "Use the public extension API, Brain::Extensions (N-02):\n#{offences.join("\n")}"
  end

  test "refuses the planted private references" do
    offences = offences_under(FIXTURES).map { it.split(": ", 2).first }

    assert_equal %w[
      intruder/app/models/intruder/spy.rb:3 intruder/app/models/intruder/spy.rb:4 intruder/app/models/intruder/spy.rb:7
      intruder/app/models/intruder/spy.rb:8 intruder/app/models/intruder/spy.rb:9 intruder/app/models/intruder/spy.rb:10
      intruder/app/models/intruder/spy.rb:11 intruder/app/models/intruder/spy.rb:12 intruder/app/models/intruder/spy.rb:13
      intruder/app/views/intruder/spies/index.html.erb:1
    ], offences
  end

  test "accepts the test-only extensions, which use the public API only" do
    assert_empty offences_under(FIXTURES).grep(/\A(?:batches|caderno|encomendas)\//)
  end

  test "scans the test-only memory provider and import entry" do
    scanned = extension_dirs(FIXTURES).flat_map { |dir| files_of(dir).map { it.relative_path_from(FIXTURES).to_s } }

    assert_includes scanned, "caderno/app/models/caderno/provider.rb"
    assert_includes scanned, "batches/app/models/batches/importer.rb"
  end

  test "knows the Core's constants and leaves the framework's alone" do
    assert_includes core_constants, "Task"
    assert_includes core_constants, "Current"
    assert_includes core_constants, "ApplicationRecord"
    assert_not_includes core_constants, "ActiveRecord"
    assert_not_includes core_constants, "SolidQueue"
    assert_not_includes core_constants, "Object"
    assert_includes core_constants, "Brain"
    assert_includes core_constants, "Eventable"
  end

  test "leaves out the gems bundled inside the application" do
    bundled = "#{Rails.root}/vendor/bundle/ruby/3.4.0/gems/solid_queue-1.0.0/app/models/solid_queue/job.rb"
    cpaths = Rails.autoloaders.main.all_expected_cpaths.merge(bundled => "SolidQueue::Job")

    assert_includes core_constants_in(cpaths, application_roots), "Task"
    assert_not_includes core_constants_in(cpaths, application_roots), "SolidQueue"
  end

  test "flags every private reference and every escape" do
    [
      "Task.find_by_code!(code)", "::Person.owner", "Brain::Error::Validation", "Brain", "Brain::Constants::INSTALLED_PORT",
      "class Spy < ApplicationRecord; end", "include Eventable", "Codes.parse(code)", "IdSequence.next_code(\"BATCH\")",
      "belongs_to :owner, class_name: \"Person\"", "\"Task\".constantize", "Object.const_get(:Task)", "task.send(:refuse)",
      "task.instance_variable_get(:@status)", "Task.class_eval { }", "ObjectSpace.each_object(Class)",
      "Object::Task.first", "ActiveRecord::Base.connection", "Batch.connection.select_all(sql)", "Batch.find_by_sql(sql)", "Task.method(:new)", "binding.local_variables",
      "Brain::Extensions.serving(command) { }", "Brain::Extensions.registry = other", "Brain::Extensions.speaking_for(model) { }",
      "Other::Thing.new", "Current.presence", "Brain::Extensions.acting_as(\"opportunities\") { }", "Brain::Extensions.asking(\"opportunities\") { }", "Brain::Extensions.drawing(\"opportunities\") { }"
    ].each { |code| assert_equal 1, offences_in(code, own: "Batches", others: %w[ Other ]).size, code }
  end

  test "allows the public API, the extension's own namespace and the framework" do
    [
      "class Batch < Brain::Extensions::Record; end", "Brain::Extensions.registry", "Batches::Batch.first", "Batch.first",
      "Rails.logger.info(\"ok\")", "I18n.t(\"batches.nav.label\")", "extend ActiveSupport::Concern", "Time.current",
      "belongs_to :batch, class_name: \"Batches::Batch\"", "puts \"Task\"", "# Task.find(1)", "task.public_send(:code)",
      "Batch.bake(title:, **fields)"
    ].each { |code| assert_empty offences_in(code, own: "Batches", others: %w[ Other ]), code }
  end

  private
    def offences_under(root)
      extension_dirs(root).flat_map do |dir|
        others = extension_dirs(root).without(dir).map { namespace_of(it) }

        files_of(dir).flat_map do |path|
          offences_in(source_of(path), own: namespace_of(dir), others:)
            .map { |line, text| "#{path.relative_path_from(root)}:#{line}: #{text}" }
        end
      end
    end

    def extension_dirs(root)
      root.glob("*/extension.yml").map(&:dirname).sort
    end

    def namespace_of(dir)
      dir.basename.to_s.camelize
    end

    def files_of(dir)
      dir.glob("**/*").select { |path| path.file? && EXTENSIONS.include?(path.extname) }
        .reject { |path| path.relative_path_from(dir).to_s.start_with?("test/") }.sort
    end

    def source_of(path)
      path.extname == ".erb" ? Erubi::Engine.new(path.read).src : path.read
    end

    def offences_in(source, own:, others:)
      lines = source.lines
      visitor = PrivateReferences.new(private_roots: core_constants + others + REFLECTION - [ own ])
      Prism.parse(source).value.accept(visitor)

      visitor.offences.uniq.map { |line| [ line, lines[line - 1].to_s.strip ] }
    end

    # Every top-level constant the Core's autoloaded code defines, outside the extensions and the tests.
    def core_constants
      @core_constants ||= core_constants_in(Rails.autoloaders.main.all_expected_cpaths, application_roots)
    end

    # The application's own autoload and eager-load roots: app/*, its concerns and lib (autoload_lib), never a gem's.
    def application_roots
      config = Rails.application.config
      (config.all_autoload_paths + config.all_eager_load_paths + config.all_autoload_once_paths).uniq
    end

    # A path counts only under one of the roots, so gems bundled inside Rails.root (vendor/bundle on CI) stay out.
    def core_constants_in(cpaths, roots)
      cpaths
        .select { |path, _| path.start_with?(*roots.map { "#{it}/" }) && !path.start_with?("#{OFFICIAL}/", "#{Rails.root.join("test")}/") }
        .map { |_, cpath| cpath.split("::").first }.uniq - %w[ Object ]
    end

    class PrivateReferences < Prism::Visitor
      attr_reader :offences

      def initialize(private_roots:)
        @private_roots = private_roots
        @offences = []
      end

      def visit_constant_read_node(node)
        check node, [ node.name.to_s ]
      end

      def visit_constant_write_node(node)
        check node, [ node.name.to_s ]
        super
      end

      def visit_constant_path_node(node)
        if (path = path_of(node))
          check node, path
        else
          super
        end
      end

      def visit_call_node(node)
        if (ESCAPES + CORE_ONLY + SQL).include?(node.name)
          offences << node.location.start_line
        elsif (name = class_name_argument(node))
          check node, name.split("::")
        end

        super
      end

      private
        def check(node, path)
          offences << node.location.start_line if private?(path)
        end

        # `Object::Task` is `Task`.
        def private?(path)
          path = path.drop_while { it == "Object" }
          if path.first == PUBLIC_API.first
            path.first(2) != PUBLIC_API
          else
            @private_roots.include?(path.first)
          end
        end

        # `A::B::C` as its names, or nil when its root is an expression rather than a constant.
        def path_of(node)
          case node
          when Prism::ConstantReadNode then [ node.name.to_s ]
          when Prism::ConstantPathNode
            if node.parent.nil?
              [ node.name.to_s ]
            elsif (parent = path_of(node.parent))
              parent + [ node.name.to_s ]
            end
          end
        end

        def class_name_argument(node)
          node.arguments&.arguments&.grep(Prism::KeywordHashNode)&.flat_map(&:elements)&.grep(Prism::AssocNode)
            &.find { it.key.is_a?(Prism::SymbolNode) && it.key.unescaped == "class_name" && it.value.is_a?(Prism::StringNode) }
            &.value&.unescaped
        end
    end
end
