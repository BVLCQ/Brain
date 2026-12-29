# Installing what an offer holds (P7-06b, ADR-0030 items 54 and 57): the steps of any install (Extension::Installation), with the offer in
# the catalog's place. Its texts are here already, so his press asks nothing of anybody; the list of the removed is the last one read.
class Extension::Offer::Installation < Extension::Installation
  # `export` is the box that has his records exported before an update that hides something in them (P7-06g).
  def initialize(offer, shown: nil, takes_records: false, export: false)
    super(offer.name, shown:, takes_records:)
    @offer, @entry, @export = offer, offer.facts, export
  end

  # The package, judged as his press will judge it, with nothing put in its place: by the rules of every start, then by those that
  # `validate` adds (ADR-0030 item 50), so one that the kit passes is one that installs.
  def look
    Extension::Catalog.refuse_listed(@name)
    refuse_installed
    (same_loaded || Extension::Shelf.alone { Extension::Shelf.beside(@name, @offer.texts) { judged(it) } })
      .tap { Declarative::Publishable.judge(it, registry:) }
      .tap { refuse :install_differs unless @offer.entry.nil? || Extension::Catalog::Index.says?(@offer.entry, it) }
  end

  private
    def current_entry
      Extension::Offer.refuse_others
      Extension::Catalog.refuse_listed(@name)
      refuse_moved_entry if @offer.entry
      refuse_installed
      refuse_moved
      @entry
    end

    # What came from the catalog is installed only while the catalog says of it, now, what it said when he read it.
    def refuse_moved_entry
      now = Extension::Catalog.entry_now(@name) { @turned_off = it }
      refuse :install_moved unless Extension::Catalog::Index.fingerprint(now) == Extension::Catalog::Index.fingerprint(@offer.entry)
    end

    def refuse_moved = (refuse :offer_moved unless @offer.shown == @shown)
    def fetch = @offer.texts
    def pin = { commit: @offer.commit, place: @offer.place }
    def told(package) = Extension::Offer.facts_of(package) == @entry ? package : refuse(:offer_moved)
end
