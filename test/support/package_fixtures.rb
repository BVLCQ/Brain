# Packages of declarative extensions in tests (N-03, spec/11 §7, P7-01b), written in a temporary folder of the test's own,
# never the owner's data folder. The sample is the bakery's orders (`pedidos_demo`).
module PackageFixtures
  extend ActiveSupport::Concern

  included do
    setup do
      # The reader judges modes (Declarative.own?), whatever the umask of the machine running the suite.
      @package_umask = File.umask(0o022)
      @packages = Pathname(File.realpath(Dir.mktmpdir("brain-packages")))
    end

    teardown do
      File.umask(@package_umask)
      Brain::Extensions::Declarative.root = nil
      FileUtils.chmod_R("u+rwX", @packages) if @packages.exist?
      FileUtils.rm_rf(@packages)
    end
  end

  # A sound package with one skill, `name.delete("_")`; `manifest` changes the manifest's fields, and `files` adds or
  # replaces files by their path.
  def write_package(name = "pedidos_demo", manifest: {}, files: {}, skill: name.delete("_"), body: "Leia os pedidos da padaria e diga o que falta entregar.")
    document = { "name" => name, "version" => "1.0.0", "requires_brain" => ">=3.0 <4", "title" => "Demo #{name}",
      "summary" => "Os pedidos da padaria.", "declarative" => { "skills" => [ skill ].compact } }.merge(manifest)
    texts = { "extension.yml" => document.to_yaml }
    texts["mcp/prompts/#{skill}.md"] = skill_text(skill, body:) if skill

    texts.merge(files).each do |path, text|
      file = @packages.join(name, path)
      file.dirname.mkpath
      file.binwrite(text)
    end
    @packages.join(name)
  end

  # A sound package with a network of its own (P7-03b), its key for the first host.
  HOSTS = %w[ api.forno-demo.example fotos.forno-demo.example ].freeze
  def write_connected(name = "pedidos_demo", hosts: HOSTS, credential: hosts.first, **manifest)
    write_package(name, skill: nil, manifest: { "egress" => hosts, "credential" => credential, "declarative" => {}, **manifest.stringify_keys }.compact)
  end

  # What only he does, on the page.
  def in_person(&) = Current.set(presence: "owner", via: "ui", &)

  # The bakery's orders as records: one type with every kind of field, states, what Brain works out, and a command for each act.
  RECORDS = { "pedido" => { "prefix" => "PED", "schema_version" => 1, "title" => "cliente", "fields" => {
    "cliente" => { "type" => "text", "required" => true, "max" => 80 }, "recado" => { "type" => "text" }, "paes" => { "type" => "integer", "min" => 1, "max" => 500 },
    "total" => { "type" => "money" }, "pago" => { "type" => "boolean" }, "entrega" => { "type" => "date" },
    "canal" => { "type" => "choice", "options" => %w[ balcao mensagem ] }, "tarefa" => { "type" => "link", "to" => "TASK" } },
    "states" => %w[ recebido producao pronto retirado ], "moves" => {
      "comecar" => { "from" => %w[ recebido ], "to" => "producao" }, "terminar" => { "from" => %w[ producao ], "to" => "pronto" },
      "refazer" => { "from" => %w[ pronto ], "to" => "producao" }, "devolver" => { "from" => %w[ producao pronto ], "to" => "recebido", "gate" => "owner" },
      "entregar" => { "from" => %w[ pronto ], "to" => "retirado", "gate" => "reason" } },
    "computed" => { "falta" => { "type" => "money", "formula" => "IF(pago, 0, total)" }, "atrasado" => { "type" => "boolean", "formula" => "AND(entrega < TODAY(), state != 'retirado')" } } } }.freeze
  COMMANDS = { **%w[ create revise show list ].to_h { [ it, { "act" => it, "record" => "pedido" } ] },
    **{ "move" => "comecar", "terminar" => "terminar", "refazer" => "refazer", "devolver" => "devolver", "entregar" => "entregar" }
      .transform_values { { "act" => "move", "record" => "pedido", "move" => it } } }.freeze

  # Their page: every part of a board, a detail and the two forms.
  SCREENS = { "board" => { "record" => "pedido", "beside" => "entrega", "texts" => %w[ recado ], "chips" => %w[ pago canal atrasado ], "order" => "entrega" },
    "detail" => { "fields" => %w[ cliente recado paes total falta pago entrega canal tarefa ], "marks" => %w[ pagar ] }, "form" => { "create" => "create", "edit" => "revise" } }.freeze
  PAY = { "pagar" => { "act" => "revise", "record" => "pedido", "fields" => %w[ pago ] } }.freeze

  # The same orders on a page that opens with a timeline of their dates, and with a list (P7-01g).
  TIMELINE = { "timeline" => { "record" => "pedido", "date" => "entrega", "beside" => "canal", "texts" => %w[ recado total ] }, **SCREENS.slice("detail", "form") }.freeze
  LIST = { "list" => { "record" => "pedido", "texts" => %w[ recado ] }, **SCREENS.slice("detail", "form") }.freeze

  # The sample with its page.
  def write_screens(screens: SCREENS, commands: { **COMMANDS, **PAY }, **) = write_records(screens:, commands:, **)

  # A sound package with records, and no skill unless asked. `labels` are its texts, written from what it brings unless given.
  # `templates` are its templates by name, and `routines` the command each one calls.
  def write_records(name = "pedidos_demo", records: RECORDS, commands: COMMANDS, templates: {}, routines: {}, screens: {}, labels: labels_of(name, records, templates:, routines:), manifest: {}, skill: nil, files: {})
    declarative = { "skills" => [ skill ].compact, "records" => records.keys, "commands" => commands.keys, "templates" => templates.keys, "screens" => screens.keys }.compact_blank
    manifest = { "routines" => routines.map { |routine, command| { "name" => routine, "in" => "auto_sync", "command" => command } }, **manifest } if routines.any?
    files = { **templates.transform_keys { "templates/#{it}.liquid" }, **files }
    parts = { "records.yml" => records, "commands.yml" => commands, "screens.yml" => screens, "locales/pt-BR.yml" => labels }.compact_blank.transform_values { it.deep_dup.to_yaml }

    FileUtils.rm_rf(@packages.join(name))
    write_package(name, manifest: { "declarative" => declarative, **manifest }, skill:, files: { **parts, **files })
  end

  def labels_of(name, records, templates: {}, routines: {})
    { name => { **{ "templates" => templates, "routines" => routines }.compact_blank.transform_values { |parts| parts.keys.index_with { |part| part.to_s.capitalize } }, "records" => records.to_h { |type, declared|
      fields = declared["fields"].is_a?(Hash) ? declared["fields"] : {}
      options = fields.select { |_, field| field.is_a?(Hash) && field["options"].is_a?(Array) }.transform_values { |field| field["options"].index_with { |option| option.to_s.capitalize } }
      [ type, { "name" => type.capitalize, "fields" => fields.keys.index_with { |field| field.to_s.capitalize }, "options" => options.presence,
        **{ "states" => declared["states"], "moves" => declared["moves"].try(:keys), "computed" => declared["computed"].try(:keys) }.compact.transform_values { |names| Array(names).index_with { |name| name.to_s.capitalize } } }.compact ]
    } } }
  end

  # The sample's type with fields changed, added or taken out (nil), and with other keys of its own.
  def records_with(fields: {}, **changes)
    type = RECORDS.fetch("pedido")
    { "pedido" => type.merge("fields" => type["fields"].merge(fields).compact, **changes.stringify_keys).compact }
  end

  # A row as a command of the package would write it, by whoever is speaking.
  def add_order(values = {}, command: "pedidos_demo.create", **provenance)
    Brain::Extensions.run(command) { ExtensionRecord.add(order_type, { "cliente" => "Heitor", **values }, **provenance) }
  end

  def order_type = Brain::Extensions.registry.packages.fetch("pedidos_demo").types.first

  def skill_text(name, body:, description: "Confere os pedidos da padaria")
    "---\nname: #{name}\ndescription: #{description}\n---\n\n#{body}\n"
  end

  # Turns one on as he does in Extensões: in person, with what the dialog showed him of its skills and its chain's.
  def turn_on_package(name = "pedidos_demo")
    acting_as(:owner) { Extension.turn_on(name, skills: Extension::Activation.new(name).skills.map(&:token)) }
  end

  # The registry this process has, read again with the test's packages in it; what was there comes back at the end.
  def with_packages
    before = loaded_now
    yield read_packages
  ensure
    put_back(before)
  end

  # The registry with the demo's sample able to load: a test-only engine has its name, and the words of that one are on the load path.
  def with_sample
    paths = I18n.load_path.dup
    I18n.load_path.reject! { it.to_s.include?("/test/fixtures/files/extensions/") }
    I18n.reload!
    with_packages { yield it }
  ensure
    I18n.load_path.replace(paths)
    TestExtension.reload_texts
  end

  # The registry and Auto-sync's round as this process has them. The round comes back as it was, never defined again: inside
  # another fixture's registry that would leave the round with that one's steps.
  def loaded_now = [ Brain::Extensions.registry, Run.kinds.fetch(AutoSync::KIND) ]

  def put_back((registry, round))
    Brain::Extensions.registry = registry
    Run.kinds[AutoSync::KIND] = round
  end

  def read_packages
    Brain::Extensions::Declarative.root = @packages
    Brain::Extensions.registry = Brain::Extensions::Registry.new.tap do |registry|
      Brain::Extensions::Loader.new(registry).load(Rails.root.join(Brain::Extensions::OFFICIAL))
      Brain::Extensions::Declarative.register(registry)
    end
    AutoSync.define
    Brain::Extensions.registry
  end

  # For a test in the browser, which goes on asking after the test's last line: Turbo asks for a link a moment after the pointer came to rest
  # over it, and the server ends a request even when the browser gave it up. No wait is enough, since one may be on its way to the server
  # still. So the package leaves between two requests and never in the middle of one, which would find its page and then not its type.
  module InBrowser
    REQUESTS = Concurrent::ReadWriteLock.new

    module Counted
      def process_action(*) = REQUESTS.with_read_lock { super }
    end

    def self.included(_) = ApplicationController.prepend(Counted)

    def put_back(*) = REQUESTS.with_write_lock { super }

    # Another's write is heard once the page's live connection is back. `visit` waits for it, and a page he goes to on the page itself shows
    # its title before. `connected` says so too soon there: the copy the browser keeps of a page has the word on it already. So the page is
    # spoken to until it hears.
    def until_refreshed
      execute_script(<<~JS)
        delete document.documentElement.dataset.heard
        addEventListener("turbo:before-stream-render", function hear(event) {
          if (event.target.getAttribute("action") !== "heard") return
          event.stopImmediatePropagation()
          event.preventDefault()
          document.documentElement.dataset.heard = ""
        }, true)
      JS
      Timeout.timeout(ApplicationSystemTestCase::SETTLE_WAIT, nil, "the page's live connection did not come back") do
        Turbo::StreamsChannel.broadcast_stream_to(Event::Broadcastable::STREAM, content: %(<turbo-stream action="heard"></turbo-stream>)) until heard?
      end
      super
    end

    private
      def heard? = page.document.has_selector?("html[data-heard]", visible: :all, wait: 0.1)
  end

  # For a matrix, whose tests are written by row: the sample's package is there, and on, for the whole of each test.
  module Loaded
    extend ActiveSupport::Concern

    included do
      include PackageFixtures

      setup do
        @loaded_before = loaded_now
        write_records
        read_packages
        turn_on_package
      end

      teardown { put_back(@loaded_before) }
    end

    private
      # What a command of the package does to the sample's order.
      def order = ExtensionRecord.find_by!(code: "PED-0001")
      def change_order(**values) = Brain::Extensions.run("pedidos_demo.revise") { order.revise(values) }
      def move_order(*moves, **given) = moves.each { |move| Brain::Extensions.run("pedidos_demo.move") { order.move(move, **given) } }
      def remove_order(record = order) = record.events.where(action: "extension_record_created").order(:id).last.undo
  end
end
