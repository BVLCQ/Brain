# A command an extension registers with a `with:` class (spec/11 §3, P3-02), at the address it declared: the catalog lists
# it while the extension is on, and the Core answers it through ExtensionCommandsController, with the same checks as its
# own commands. The route asks it, as a constraint after every Core route, against the registry in memory, so routing
# never queries and the owner guard runs first (#221). Whether the extension is on is the controller's question, after
# authentication: while it is off the command is no command (O-05).
class ExtensionCommand
  attr_reader :entry

  class << self
    # The served commands every loaded extension registered, on or off.
    def all
      Brain::Extensions.registry.entries(:command).select { it.attributes[:with] }.map { new(it) }
    end

    # Those whose extension is on: the ones the catalog lists.
    def served
      Brain::Extensions.slots(:command).select { it.attributes[:with] }.map { new(it) }
    end

    # The command a request names, by verb and address (a HEAD is a GET), on or off, or nil.
    def find(verb, path)
      verb = verb.to_s.downcase.sub("head", "get")
      all.find { it.verb == verb && it.path == path }
    end

    def matches?(request)
      find(request.request_method, "/#{request.path_parameters[:path]}").present?
    end

    # Whether a GET at the request's address is the form of an extension's write command (P3-11a): the route's
    # constraint, in memory, as `matches?` is.
    def form_at?(request)
      address = "/#{request.path_parameters[:path]}"
      all.any? { it.form? && it.path == address }
    end
  end

  def initialize(entry)
    @entry = entry
  end

  def name = entry.key
  def extension = entry.extension
  def verb = entry.attributes[:verb]
  def path = entry.attributes[:path]

  # What a gated command would write with these params, as its class works it out (`plan`, spec/11 §4): its `lines` are
  # what the gate's dialog shows, its `to_h` is what the ticket binds. Nil for one that writes only its params, whose gate
  # shows and binds those; a structural one always answers it. It is worked out as the extension, like the call, and where
  # every write is refused: what it wrote would stay, with the owner's name on it and never shown. Its lines and values are
  # read there, once, into a Gate::Plan: nothing of the extension's runs after the guard, and the ticket binds the lines too.
  def plan(params)
    if declaration.gate == "structural" || with_class.respond_to?(:plan)
      ActiveRecord::Base.while_preventing_writes { Brain::Extensions.serving(entry) { read_plan(with_class.try(:plan, params)) } }
    end
  rescue ActiveRecord::ReadOnlyError
    refuse :command_plan_wrote
  end

  def on?
    Brain::Extensions.on?(extension)
  end

  # Whether the owner's page has a form for it (P3-11a): a write with a control (`ui: true`), whose GET at its address
  # opens the form over the extension's page. A move of a package has none, nor has a door's action with no gate (J-08): it is one press, and there is nothing to fill in.
  def form?
    !declaration.read? && declaration.ui && !press?
  end

  def press? = of_package&.act == "move" || (entry.attributes[:kind] == "door" && entry.attributes[:gate] == "none")

  # Whether it edits a record: its class answers the values its form opens with (`form_values`, ADR-0002's amendment).
  def edits?
    of_package ? of_package.act == "revise" : with_class.respond_to?(:form_values)
  end

  # The command as its package declares it; nil for an extension with code.
  def of_package = Brain::Extensions::Declarative::Command.of(entry)

  # The record's values its edit form opens with, as the class answers them, or nothing.
  def form_values(params)
    if !edits? then {}
    elsif of_package then of_package.form_values(params)
    else Brain::Extensions.asking(extension) { with_class.form_values(params) }
    end
  end

  # The extension's first registered page: where a form with no record opens over, and where a successful post lands.
  def first_page
    Brain::Extensions.registry.entries(:page).find { it.extension == extension }
  end

  # Where the owner's page lands after the command ran (ADR-0002's amendment): the record's page when the handler
  # answered a `code` the extension's page holds, else the extension's first page.
  def landing_path(data)
    if (code = Brain::Extensions.code(data["code"])) && (root = first_page&.attributes&.dig(:path)) && ExtensionPage.find("#{root}/#{code}")&.extension == extension
      "#{root}/#{code}"
    else
      first_page&.attributes&.dig(:path)
    end
  end

  # What the catalog and the command layer judge the call by, built like a Core command's.
  def declaration
    @declaration ||= Brain::Commands::Declaration.build(name, controller_path: "extension_commands", action: "call", owner: extension,
      kind: entry.attributes[:kind], gate: entry.attributes[:gate], inverse: entry.attributes[:inverse],
      irreversible: entry.attributes[:irreversible].present?, params: entry.attributes[:params], example: entry.attributes[:example],
      ui: entry.attributes[:ui] == true, summary_key: entry.attributes[:summary], irreversible_key: entry.attributes[:irreversible].presence,
      no_ui_key: (entry.attributes[:ui] unless entry.attributes[:ui] == true), owner_word: entry.attributes[:owner_word], attended: entry.attributes[:attended], in_person: entry.attributes[:in_person],
      phone: entry.attributes.fetch(:phone, false))
  end

  # Runs the extension's class with the checked params, as the command and as its extension (R5, spec/11 §5.4, R7), in one
  # transaction, and answers what it returns. A read cannot write, whatever the extension declared: its writes are refused, and so are
  # those of any command called where nothing may be written, which this never opens again.
  def call(params)
    ActiveRecord::Base.while_preventing_writes(declaration.read? || ActiveRecord::Base.current_preventing_writes) do
      ActiveRecord::Base.transaction(requires_new: true) do
        Brain::Extensions.serving(entry) { with_class.call(params) }.tap do |result|
          refuse(:command_result) unless result.is_a?(Hash)
        end
      end
    end
  rescue ActiveRecord::ReadOnlyError
    raise Brain::Error::ForbiddenPresence, I18n.t("brain.errors.read_command_wrote", command: name)
  end

  private
    # Without lines to show or values to bind, the gate would fall back to the params, and approve what nobody read.
    def read_plan(plan)
      refuse(:command_plan) unless plan.respond_to?(:to_h)
      payload = plan.to_h.as_json
      sheet = sheet_of(payload)
      lines = sheet ? sheet.lines : plan.try(:lines)
      refuse(:command_plan) unless lines.is_a?(Array) && lines.any? && lines.all? { it.is_a?(Gate::Line) && !it.blank? }

      Gate::Plan.new(lines: lines.dup, rests_on: payload, destination: sheet ? sheet.destination : plan.try(:destination), warning: plan.try(:warning), trouble: plan.try(:trouble))
    end

    # What a door hands to his calendar or his Drive is told by the Core, from the payload itself: the extension's own words could say something else.
    def sheet_of(payload)
      return unless declaration.kind == "door" && payload.is_a?(Hash)

      turns = payload["kind"] == Doors::Folder::StandingYes::KIND ? Doors::Folder : Doors::Attempt.in_turns(payload["kind"])
      turns&.sheet(payload)
    end

    def refuse(reason)
      raise Brain::Extensions::Refused.new(reason, field: "command", extension:, command: name)
    end

    def with_class = entry.attributes[:with].constantize
end
