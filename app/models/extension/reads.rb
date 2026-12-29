# What a package reads of Brain, as he accepted it (R6, ADR-0030 item 27). His Ligar keeps what the package said it reads, and a package
# that says it reads more since gets a reading of nothing (P7-02) until he accepts it in the same dialog. It stays on meanwhile. An official
# extension's reads are Brain's own, and nobody is asked for them. It is no yes to a host of the package's, which is asked apart.
module Extension::Reads
  extend ActiveSupport::Concern

  # An update keeps of them what the new version still reads: one it dropped is asked again if it comes back.
  ACCEPTS = %w[ extension_enabled extension_reads_accepted extension_updated ].freeze

  included do
    acts :reads_accepted, as: :owner_act, irreversible: "he read what it reads; turning the extension off stops it"
  end

  # What a package says it reads, each as the dialog shows it to him and has it back with his press.
  def self.tokens(name) = declared(name).map { "#{name}@#{it}" }
  def self.declared(name) = Brain::Extensions.registry.packages[name]&.manifest&.reads.to_a

  # What it says it reads that he has not accepted. One turned on before the event kept it, or by an agent, has none accepted.
  def reads_to_accept = Extension::Reads.declared(name).then { it.any? ? it - accepted_reads.to_a : it }

  def refuse_unaccepted_reads
    raise Brain::Extensions::Refused.new(:reads_unaccepted, field: "extension", extension: name) if reads_to_accept.any?
  end

  private
    def accepted_reads = events.where(action: ACCEPTS).order(id: :desc).pluck(:particulars).find { it.key?("reads") }&.fetch("reads")

    # What his press to turn it on accepts: of what it declares, what the dialog showed him (`shown`); nil when it is no press of his, or no
    # package. A switch that turns one on at once shows nothing, so it accepts nothing of what the dialog is there to show.
    def reads_taken(shown)
      return unless Current.voice == "owner" && Brain::Extensions.registry.packages.key?(name)

      Extension::Reads.declared(name).select { shown ? shown.include?("#{name}@#{it}") : !Extension::Permissions.sensitive?(it) }
    end

    # One that is on already: he accepts all of it as it is now, or nothing.
    def accept_reads(shown, prov:, source:)
      return if shown.nil? || reads_to_accept.empty?

      raise Brain::Error::ForbiddenPresence, I18n.t("extensions.refusals.reads_owner", extension: name) unless Current.voice == "owner"
      raise Brain::Extensions::Refused.new(:reads_unshown, field: "reads", extension: name) if (Extension::Reads.tokens(name) - shown).any?

      track_event :reads_accepted, prov:, source:, particulars: { extension: name, reads: Extension::Reads.declared(name) }
    end
end
