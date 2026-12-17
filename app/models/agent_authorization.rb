# What `brain auth login` asks the owner for, on the "Autorizar" page (spec/03 §3): a token for the terminal that opened
# it. The terminal makes the token itself and keeps it; the address it opens carries only the token's SHA-256 digest, a
# one-time `state`, the loopback port it listens on (`callback_port`, since a URL helper reads `port` as the server's own),
# and a name. When the owner clicks Autorizar, his session issues the token by that digest (AccessToken.issue) and the
# browser goes back to the terminal with the `state` alone, so the token is never in an address, a log, a page or the
# browser's history, and nothing that comes back can carry one.
#
# Nothing here is trusted: every field is checked before the page shows a thing, and the address the browser goes back
# to is built from the checked port and state only, always `http://127.0.0.1:<port>/callback`.
class AgentAuthorization
  include ActiveModel::Model
  include ActiveModel::Attributes

  STATE = /\A[A-Za-z0-9_-]{32,128}\z/
  # Ports below 1024 are the system's; a terminal listens on an ephemeral one.
  PORTS = 1024..65_535
  CALLBACK = "/callback".freeze
  # Answers the terminal when the owner says no.
  DENIED = "recusado".freeze

  attribute :digest, :string
  attribute :state, :string
  attribute :callback_port, :string
  attribute :name, :string

  validates :digest, format: { with: AccessToken::DIGEST }
  validates :state, format: { with: STATE }
  validates :callback_port, format: { with: /\A\d{4,5}\z/ }
  validate :callback_port_in_range
  validates :name, length: { maximum: AccessToken::NAME_MAX }

  # The params the terminal sent, and nothing else; a value that is not text is no value.
  def self.from(params)
    fields = %i[ digest state callback_port name ]
    new(**fields.index_with { params[it].is_a?(String) ? params[it] : nil })
  end

  # The same eight characters the terminal prints, so the owner knows this page is the one his terminal opened.
  def match_code
    digest.to_s.first(8).upcase.scan(/.{4}/).join("-")
  end

  def label
    name.to_s.squish.presence
  end

  # The only place the browser is sent back to: the terminal's own listener.
  def callback_url(error: nil)
    "#{loopback_origin}#{CALLBACK}?#{URI.encode_www_form({ state:, error: }.compact)}" if valid?
  end

  def loopback_origin
    "http://127.0.0.1:#{callback_port.to_i}" if valid?
  end

  private
    def callback_port_in_range
      errors.add(:callback_port, :inclusion) unless PORTS.cover?(callback_port.to_i)
    end
end
