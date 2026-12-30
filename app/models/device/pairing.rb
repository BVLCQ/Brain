# Pairing takes both screens (ADR-0035 item 7). The owner asks for a code at the computer; the phone offers it, and gets a number
# and nothing else; he compares the two numbers and authorises, at the computer.
#
# The row that waits is no fact yet, so it has no event: the one there is says he authorised a phone. One waits at a time.
module Device::Pairing
  extend ActiveSupport::Concern

  # Crockford's 32: no I, L, O or U, which a person reads as something else. Eight of them are 40 bits.
  ALPHABET = [ *"0".."9", *("A".."Z").to_a - %w[ I L O U ] ].freeze
  CODE_LENGTH = 8
  GOOD_FOR = 2.minutes
  TRIES = 5
  # How long the computer's page still says why a code ended.
  TOLD_FOR = 10.minutes
  # Of this process alone: a code is worked out from it and never written, so it dies with Brain's restart, and the digest in the
  # database cannot be tried against every code there is.
  KEY = SecureRandom.random_bytes(32).freeze

  included do
    acts :authorized, as: :owner_act, undo: ->(_event, source: nil, **) { take_away(source:) }
  end

  class_methods do
    # A new code, in place of the one that waited.
    def start_pairing
      refuse_unless_in_person

      transaction do
        forget_pairing
        create!(status: "pareando", code_digest: SecureRandom.hex(32), code_ends_at: GOOD_FOR.from_now).tap { it.update!(code_digest: digest_of_code(it.pairing_code)) }
      end
    end

    # The pairing that waits now, its time and its tries not over, or nil.
    def waiting
      find_by(status: "pareando")&.then { it unless it.ended }
    end

    # Why the last code is no longer good, for the page of who made it: `tries` is somebody else's doing, or his own typing.
    def why_ended
      find_by(status: "pareando")&.then { it.ended if it.code_ends_at > TOLD_FOR.ago }
    end

    # What a phone offers: answers the secret of its cookie when the code is the one that waits, and nil for anything else, with no
    # word of why. The code is spent by the first that offers it, and dead after TRIES wrong ones.
    def offer(code, user_agent: nil)
      transaction do
        waited = waiting or return
        return if waited.offered?

        if ActiveSupport::SecurityUtils.secure_compare(waited.code_digest, digest_of_code(plain_code(code)))
          SecureRandom.urlsafe_base64(32).tap { |secret| waited.update!(session_digest: digest(secret), code_ends_at: GOOD_FOR.from_now, **described(user_agent)) }
        else
          waited.increment!(:code_tries)
          nil
        end
      end
    end

    # What waited is no longer good: another code took its place, he refused it, the way went off, or Brain stopped, was copied or was
    # restored. By its `id`, only the one a page showed him: another window may have made a new one since.
    def forget_pairing(id = nil)
      where(status: "pareando").merge(id ? where(id:) : all).delete_all
    end

    def refuse_unless_in_person
      raise Brain::Error::ForbiddenPresence, I18n.t("phones.refusals.in_person") unless Current.voice == "owner"
    end

    private
      def digest_of_code(code) = OpenSSL::HMAC.hexdigest("SHA256", KEY, "digest #{code}")

      # As he typed it: small letters, spaces and dashes, and the letters that look like a number.
      def plain_code(code)
        code.to_s.first(40).upcase.delete("^0-9A-Z").tr("OIL", "011")
      end

      def described(user_agent)
        case user_agent.to_s
        when /iPhone/ then { kind: "iphone", name: free_name("iPhone") }
        when /Android/ then { kind: "android", name: free_name("Android") }
        else { kind: "outro", name: free_name(I18n.t("phones.unnamed")) }
        end
      end
  end

  # The code, for as long as the process that made it lives. Never `code`: that is what an event writes down of its record.
  def pairing_code
    bytes = OpenSSL::HMAC.digest("SHA256", KEY, "code #{id} #{created_at.to_fs(:usec)}").bytes
    bytes.first(CODE_LENGTH).map { ALPHABET[it % ALPHABET.size] }.join
  end

  def ended
    if code_tries >= TRIES then "tries"
    elsif code_ends_at.past? then "late"
    end
  end

  # Whether a phone offered the code already.
  def offered? = pairing? && session_digest.present?

  # The two digits both screens show, of this code and this phone. The phone that was refused has none.
  def number
    format("%02d", Digest::SHA256.hexdigest("#{code_digest} #{session_digest}").to_i(16) % 100) if offered?
  end

  # The one act that lets a phone in: his, at the computer, for the number he was shown. An agent, relaying him or not, an
  # unattended run, an extension and a phone never do it. His voice alone is not enough, since the code of an extension that a page of his
  # draws runs in it: only the press of "É este", for this very phone, says `Current.letting_in`. With no `name` it keeps the one it came with.
  def let_in(number:, name: nil)
    self.class.refuse_unless_in_person
    raise Brain::Error::ForbiddenPresence, I18n.t("phones.refusals.in_person") unless Current.letting_in == id

    with_lock do
      unless offered? && ended.nil? && self.number == number.to_s
        raise Brain::Error::Validation.new(I18n.t("phones.refusals.pairing_over"), field: "number")
      end

      self.name = name if self.class.new(name:).name
      raise Brain::Error::Validation.new(I18n.t("phones.refusals.name", max: Device::NAME_MAX), field: "name") if self.name.size > Device::NAME_MAX

      update!(status: "autorizado", code_digest: nil, code_ends_at: nil, last_used_at: Time.current, session_ends_at: Device::Access::UNUSED_FOR.from_now)
      track_event :authorized, particulars: { name: self.name, kind: }
    end
  end
end
