# A kind of source on Fontes (spec/07 §7), as the extension that reads it registered it (N-02, spec/11 §3): the words
# for it, the read tools each agent starts with, the hard signal it feeds (G-07), and how it is read. Fontes knows a kind
# only through here, whether its extension is on or off: off, its rows stay and nothing new is taken (O-05, R14).
class Source::Kind < Data.define(:key, :extension, :label, :target_hint, :sample, :read_tools, :write_tools, :signal, :on_change, :quiet)
  class << self
    def all = from(Brain::Extensions.registry.entries(:source_kind))

    # What Nova fonte offers now: the kinds of the extensions that are on, by name.
    def offered
      from(Brain::Extensions.slots(:source_kind)).sort_by { Folding.fold(it.label) }
    end

    # The kind as registered, or nil when no loaded extension reads it: one that is gone from this Brain, or never was here.
    def find(key) = all.find { it.key == key.to_s }

    # The agents of his that reach Brain, by kind; one Brain does not connect by itself, which has only a token, is nil.
    def agents
      Harness.connected.order(:id).pluck(:agent_kind) + (AccessToken.active.for_other_agent.exists? ? [ nil ] : [])
    end

    # The tools known to write (Q-70 B), by their own names, with no server: those each kind's extension lists, on or off, since the
    # agent loads his connectors whole, and those of the doors that do not read.
    def write_tools
      doors = Brain::Extensions.registry.entries(:door).flat_map { it.attributes[:tools].to_a }.filter_map { it[Brain::Extensions::ReadTool::FORM, :tool] }
      (all.flat_map(&:write_tools) + doors.select { Brain::Extensions::ReadTool.writes?(it) }).uniq.sort
    end

    # The hard signals (G-07) his stopped sources would bring, each with the titles of their extensions, unless another
    # source of his that is read brings the same one: a meeting from Granola while Google is off. A followed repository is
    # a source too (ADR-0019 item 13). What he never listed is never said to have stopped.
    def signals_stopped
      sources = Source.where(enabled: true).to_a
      read, stopped = sources.select(&:read?).map(&:registered_kind), sources.select(&:stopped?).filter_map(&:registered_kind)
      (Brain::Extensions.on?(AutoSync::Steps::REPOSITORIES) ? read : stopped).concat(of_repositories)

      stopped.select(&:signal).reject { read.map(&:signal).include?(it.signal) }.sort_by { Evidence::KINDS.index(it.signal) }.group_by(&:signal)
        .transform_values { |kinds| kinds.map(&:extension_title).uniq.sort_by { Folding.fold(it) } }
    end

    private
      # The kinds that Repositórios' list feeds, while he follows a repository.
      def of_repositories
        Repository.exists? ? all.select(&:repository?) : []
      end

      def from(entries)
        entries.map { new(key: it.key, extension: it.extension, **it.attributes) }
      end
  end

  def label = I18n.t(super)
  def target_hint = I18n.t(super)
  def sample = I18n.t(super)
  def extension_title = manifest.title || extension

  # Its name in the form's list: the kind, and where it comes from when the kind does not say it.
  def option
    label == extension_title ? label : "#{label} · #{extension_title}"
  end

  # The tools an agent of this kind reads it with unless the owner named others: none for an agent nobody proved (P0-07).
  def tools_for(agent) = read_tools.fetch(agent.to_s, [])

  # Whether nobody named the tools his agents read it with (ADR-0019 item 26): not one of those that reach Brain has any,
  # whichever was connected first, or, while none does, no agent at all. An extension with a routine of its own, as
  # Repositórios git, reads it itself.
  def toolless?
    return false if manifest.routines.any?

    agents = self.class.agents
    agents.empty? ? read_tools.empty? : agents.none? { tools_for(it).any? }
  end

  # Whether Brain reads it itself, from the folders on Repositórios (ADR-0019 item 13).
  def repository? = extension == AutoSync::Steps::REPOSITORIES

  private
    def manifest = Brain::Extensions.registry.manifest(extension)
end
