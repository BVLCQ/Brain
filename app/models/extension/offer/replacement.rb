# Another version in the place of the one he has, from where he has it (P7-06c, ADR-0030 items 60 to 62). It is judged against everything but
# the version it takes the place of, as one about to come in, and so is whoever depends on it. The one he has works until the last step: the
# row, its event, both folders and what is loaded change together, or go back together.
class Extension::Offer::Replacement < Extension::Offer::Installation
  def update? = true
  # Whether the one he had was on by his switch and not loaded, so it works again only now.
  def comes_back? = @comes_back || false

  private
    def refuse_installed = (refuse :offer_moved unless @offer.update?)

    # Before anything of the one he has changes: an export that fails updates nothing, and neither does a record that changed since (`place`).
    def keep_records = (@exports = Extension::Records.export([ @name ]) if @export)

    def against = @against ||= registry.without(@name)
    def known = ->(_package) { false }

    def judged(folder)
      super.tap do |package|
        dependent, why = Declarative::Loader.new(against, folder.dirname).broken_by(package)&.first
        refuse :update_breaks, title: against.shown_title(dependent), why: why if dependent
      end
    end

    def place(texts)
      refuse :install_digest unless Declarative::Package.digest_of(texts) == digest

      before, had = registry, row.content_digest
      @comes_back = row.enabled && !@offer.difference.known?
      Extension::Shelf.beside(@name, texts) do |folder|
        package, placed = told(judged(folder)), nil
        row.update_to(package, **pin) do |event|
          refuse :update_records if Extension::Records.moved_since?(exports)
          placed = event.id
          @set_aside = Extension::Shelf.set_aside(@name) if Extension::Shelf.there?(@name)
          Extension::Shelf.put(folder, @name)
          Extension::Shelf.exchange(package)
        end
        drop_copies had, digest
      rescue StandardError
        unless placed && Event.exists?(placed)
          take_back(folder)
          go_on_with(before)
        end
        raise
      end
    end

    # What was loaded is loaded again, with its words, which the new one's may have taken the place of.
    def go_on_with(before)
      Brain::Extensions.registry = before
      before.packages[@name]&.then { Extension::Shelf.exchange(it) }
    end
end
