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
  end

  def initialize(entry)
    @entry = entry
  end

  def name = entry.key
  def extension = entry.extension
  def verb = entry.attributes[:verb]
  def path = entry.attributes[:path]

  def on?
    Brain::Extensions.on?(extension)
  end

  # What the catalog and the command layer judge the call by, built like a Core command's.
  def declaration
    @declaration ||= Brain::Commands::Declaration.build(name, controller_path: "extension_commands", action: "call", owner: extension,
      kind: entry.attributes[:kind], gate: entry.attributes[:gate], inverse: entry.attributes[:inverse],
      irreversible: entry.attributes[:irreversible].present?, params: entry.attributes[:params], example: entry.attributes[:example],
      ui: entry.attributes[:ui] == true, summary_key: entry.attributes[:summary], irreversible_key: entry.attributes[:irreversible].presence,
      no_ui_key: (entry.attributes[:ui] unless entry.attributes[:ui] == true))
  end

  # Runs the extension's class with the checked params, as the command and as its extension (R5, spec/11 §5.4, R7), in one
  # transaction, and answers what it returns. A read cannot write, whatever the extension declared: its writes are refused.
  def call(params)
    ActiveRecord::Base.while_preventing_writes(declaration.read?) do
      ActiveRecord::Base.transaction(requires_new: true) do
        Brain::Extensions.serving(entry) { entry.attributes[:with].constantize.call(params) }.tap do |result|
          raise Brain::Extensions::Refused.new(:command_result, field: "command", extension:, command: name) unless result.is_a?(Hash)
        end
      end
    end
  rescue ActiveRecord::ReadOnlyError
    raise Brain::Error::ForbiddenPresence, I18n.t("brain.errors.read_command_wrote", command: name)
  end
end
