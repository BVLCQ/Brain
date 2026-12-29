# What lets an authorised phone in, and what ends it (ADR-0035 items 6 and 11): the secret in its cookie, of which Brain keeps the
# digest, asked for on every request.
module Device::Access
  extend ActiveSupport::Concern

  # Without use for this long, the phone is out.
  UNUSED_FOR = 30.days
  # How stale the last use may get before another writes it.
  USE_GRANULARITY = AccessToken::USE_GRANULARITY

  included do
    owner_acts :taken_away
    acts :taken_away, as: :owner_act, irreversible: "the phone's session is gone: he authorises it again"
  end

  class_methods do
    # The device this secret is of, whatever its state.
    def by_secret(secret)
      find_by(session_digest: digest(secret)) if secret.present?
    end

    def digest(secret) = Digest::SHA256.hexdigest(secret.to_s)

    # Tirar todos: each phone that has, or may get back, a way in.
    def take_all_away(source: nil)
      transaction { where.not(status: "pareando").where.not(session_digest: nil).each { it.take_away(source:) } }
    end

    # Closes the live sockets of every phone.
    def drop_sockets
      where(status: "autorizado").pluck(:id).each { drop_socket(it) }
    end

    def drop_socket(id)
      ActionCable.server.remote_connections.where(phone: id).disconnect(reconnect: false)
    end
  end

  # The status and the end are judged together: a copy may bring back a phone `autorizado` whose session ended.
  def let_in?
    status == "autorizado" && session_ends_at.present? && session_ends_at.future?
  end

  # Tirar o acesso: his act, by his hand or an agent's with his words. The phone is out at its next request, and its digest goes, so
  # no copy turns it on again: also one that a restore had shut, which still has its own (ADR-0025 item 25).
  def take_away(source: nil)
    raise Brain::Error::Validation.new(I18n.t("phones.refusals.gone"), field: "status") if pairing? || session_digest.nil?

    transaction do
      update!(status: "retirado", taken_away_at: Time.current, session_digest: nil)
      track_event :taken_away, source:, particulars: { name:, kind: }
    end
    ActiveRecord.after_all_transactions_commit { self.class.drop_socket(id) }
  end

  # Brain's own bookkeeping, with no event: the last use, which moves the end. Answers whether it was written. Never on a phone taken
  # away while the request came in.
  def note_use
    return false unless last_used_at.nil? || last_used_at < USE_GRANULARITY.ago

    self.class.where(id:, status: "autorizado").update_all(last_used_at: Time.current, session_ends_at: UNUSED_FOR.from_now).positive?
  end
end
