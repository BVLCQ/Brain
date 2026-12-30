# Configurações › Celular (ADR-0035, the owner's pick A of `celular`): where the owner stands of three steps, the way, the safe address and
# his phones, and what of each the page says. The way's words are its extension's (Phone::Look); no vendor is named here (N-02).
class Configurations::Phones
  # An extension that gives a way: one of those that are on, or that he may turn on.
  Offer = Data.define(:name, :title, :official)
  DONE_LISTED = 4

  # `asked` is the extension the page is asked for, when more than one gives a way; `look`, what is known already of how it stands.
  def initialize(asked: nil, look: nil)
    @asked, @look = asked, look
  end

  # The one that is on, or that is about to be again after a start.
  def way = @way ||= Phone::Way.open || Phone::Way.resting
  def resting? = way.present? && Phone::Way.open.nil?

  def offers = given.first
  def offers_off = given.last

  # The one the page is about: the open one's, the one asked for, the last that was open, or the first.
  def offer
    @offer ||= [ way&.extension, @asked, last_said&.particulars&.fetch("extension", nil) ].compact.lazy.filter_map { |name| offers.find { it.name == name } }.first || offers.first
  end

  # Why no phone can come to this copy of Brain, whatever the way: only an installed one listens for them (Brain::PhonePort).
  def unserved
    return if Brain::PhonePort.number

    if Demo.inside? then "demo"
    elsif Brain::PhonePort.wanted? then "no_port"
    else "checkout"
    end
  end

  # Asked of the extension once a page, and never while a pairing is on it: the page is drawn again at each step of that one.
  def look = @look ||= Phone::Look.of(offer.name)

  # The first step's name: the extension's own, or its title.
  def way_title = Phone::Look.title_of(offer.name) || offer.title

  def problem = (look.problem if offer && !unserved)

  def waiting
    return @waiting if defined?(@waiting)
    @waiting = way && Device.waiting
  end

  def ended
    return @ended if defined?(@ended)
    @ended = way && Device.why_ended
  end

  # The pairing on the page, waiting or over.
  def pairing_id = waiting&.id || (Device.find_by(status: "pareando")&.id if ended)

  def pairing? = !!(waiting || ended)

  # The step he is at, or nil when the three are done: then the page is the switch and the phones.
  def step
    if way then "phone" if !resting? && (pairing? || (devices.none? && !problem))
    elsif problem then problem.step unless opened_before?
    elsif !opened_before? || !look.accepted? then "address"
    end
  end

  def opened_before? = last_said.present?

  # When Brain closed the way by itself, and he did not open it since.
  def closed_by_brain_at
    last_said.created_at if way.nil? && last_said&.action == "extension_phone_way_closed" && last_said.presence == "system"
  end

  # The problem that made it, in the extension's words.
  def closed_why = (last_said.particulars["why"] if closed_by_brain_at)

  # The extensions whose address may still be on with the door closed: one Brain could not take back.
  def leaving = @leaving ||= Phone::Way.leaving.map { offer_of(it) }

  def devices = @devices ||= Device.listed.sort_by { [ it.let_in? ? 0 : 1, -(it.last_used_at || it.created_at).to_f ] }

  # The last things done from a phone of his.
  def done = Event.where.not(device_id: nil).includes(:device).order(id: :desc).limit(DONE_LISTED).to_a

  # What changes on the page while a phone answers. It names no code and no number.
  def signature = Digest::SHA256.hexdigest([ pairing_id, waiting&.offered?, ended, way&.origin ].to_json).first(16)

  private
    def given
      @given ||= Brain::Extensions.registry.entries(:phone_way).map(&:extension).uniq.map { offer_of(it) }.partition { Brain::Extensions.on?(it.name) }
    end

    def offer_of(name) = Offer.new(name:, title: Extension::Natives.title_of(name), official: Extension.find_by(name:)&.kind == "official")

    def last_said
      return @last_said if defined?(@last_said)
      @last_said = Event.where(action: %w[ extension_phone_way_opened extension_phone_way_closed ]).order(:id).last
    end
end
