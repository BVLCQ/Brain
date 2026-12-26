# A step of the setup wizard: the Core's, worded in the locale, or an extension's, with its own label and template
# (`wizard_step`, spec/11 §3). `informs` says it carries what only the owner knows, so it can still be missing.
class Setup::Step < Data.define(:key, :group, :informs, :entry)
  PATH = "/configuracao/"

  def self.of(entry)
    new(key: entry.key, group: entry.attributes[:at] == :inicio ? "voce" : "conexoes", informs: false, entry:)
  end

  def initialize(entry: nil, **)
    super
  end

  # A step's address, or nil for anything else: where a form of the wizard may send the owner back (`return_to`).
  def self.address(path)
    path if path.is_a?(String) && path.match?(%r{\A#{PATH}[a-z][a-z0-9_]*\z})
  end

  def path
    "#{PATH}#{key}"
  end

  def name
    entry ? I18n.t(entry.attributes[:label]) : I18n.t("setup.names.#{key}")
  end

  def title
    entry ? name : I18n.t("setup.titles.#{key}")
  end

  def purpose
    I18n.t("setup.purposes.#{key}") unless entry
  end

  # Whether Pular is offered, which leaves a task (Setup::Skip): what only the owner knows may wait, but for who he is, whom
  # the task needs.
  def skippable?
    informs && key != "voce"
  end

  # The task that skipping it leaves, by its title.
  def skipping
    I18n.t("setup.skips.tasks.#{key}")
  end

  # What the originals he gives a step say of where they came from.
  def source
    "configuração: #{key}"
  end

  def group_name
    I18n.t("setup.groups.#{group}")
  end

  # One sentence of what an extension is, from its manifest.
  def summary
    Brain::Extensions.registry.manifest(entry.extension).summary
  end
end
