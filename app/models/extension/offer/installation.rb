# Installing what an offer holds (P7-06b, ADR-0030 items 54 and 57): the steps of any install (Extension::Installation), with the offer in
# the catalog's place. Its texts are here already, so his press asks nothing of anybody; the list of the removed is the last one read.
class Extension::Offer::Installation < Extension::Installation
  def initialize(offer, shown: nil, takes_records: false)
    super(offer.name, shown:, takes_records:)
    @offer, @entry = offer, offer.facts
  end

  # The package, judged as his press will judge it, with nothing put in its place: by the rules of every start, then by those that
  # `validate` adds (ADR-0030 item 50), so one that the kit passes is one that installs.
  def look
    Extension::Catalog.refuse_listed(@name)
    refuse_installed
    (same_loaded || Extension::Shelf.alone { Extension::Shelf.beside(@name, @offer.texts) { judged(it) } })
      .tap { Declarative::Publishable.judge(it, registry:) }
  end

  private
    def current_entry
      Extension::Offer.refuse_others
      Extension::Catalog.refuse_listed(@name)
      refuse_installed
      refuse_moved
      @entry
    end

    def refuse_moved = (refuse :offer_moved unless @offer.shown == @shown)
    def fetch = @offer.texts
    def pin = { commit: @offer.commit, place: @offer.place }
    def told(package) = Extension::Offer.facts_of(package) == @entry ? package : refuse(:offer_moved)
end
