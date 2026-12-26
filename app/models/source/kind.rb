# A kind of source on Fontes (spec/07 §7), as the extension that reads it registered it (N-02, spec/11 §3): the words
# for it, the read tools each agent starts with, the hard signal it feeds (G-07), and how it is read. Fontes knows a kind
# only through here, whether its extension is on or off: off, its rows stay and nothing new is taken (O-05, R14).
class Source::Kind < Data.define(:key, :extension, :label, :target_hint, :sample, :read_tools, :signal, :on_change, :quiet)
  # Still the Core's, until their extensions land (P4-13c): offered though no extension is loaded for them, with no tools
  # and nothing for the setup wizard to show.
  CORE = { "slack" => false, "jira" => false, "granola" => true }.map do |key, quiet|
    new(key:, extension: key, label: "configurations.sources.show.kinds.#{key}", target_hint: nil, sample: nil, read_tools: {}.freeze,
      signal: nil, on_change: false, quiet:)
  end.freeze

  class << self
    def all = from(Brain::Extensions.registry.entries(:source_kind)) + CORE

    # What Nova fonte offers now: the kinds of the extensions that are on, by name.
    def offered
      (from(Brain::Extensions.slots(:source_kind)) + CORE).sort_by { Folding.fold(it.label) }
    end

    # The kind as registered, or nil when no loaded extension reads it: one that is gone from this Brain, or never was here.
    def find(key) = all.find { it.key == key.to_s }

    def core?(key) = CORE.any? { it.key == key.to_s }

    private
      def from(entries)
        entries.map { new(key: it.key, extension: it.extension, **it.attributes) }
      end
  end

  def label = I18n.t(super)
  def target_hint = super&.then { I18n.t(it) }
  def sample = super&.then { I18n.t(it) }

  def extension_title
    Brain::Extensions.registry.manifest(extension)&.title || I18n.t(extension, scope: "configurations.sources.show.extensions", default: extension)
  end

  # Its name in the form's list: the kind, and where it comes from when the kind does not say it.
  def option
    label == extension_title ? label : "#{label} · #{extension_title}"
  end

  # The tools an agent of this kind reads it with unless the owner named others: none for an agent nobody proved (P0-07).
  def tools_for(agent) = read_tools.fetch(agent.to_s, [])
end
