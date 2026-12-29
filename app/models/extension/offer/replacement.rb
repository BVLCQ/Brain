# Another version in the place of the one he has, from where he has it (P7-06c, ADR-0030 items 60 to 62). It is judged against everything but
# the version it takes the place of, as one about to come in, and so is whoever depends on it. The one he has works until the last step: the
# row, its event, both folders and what is loaded change together, or go back together.
class Extension::Offer::Replacement < Extension::Offer::Installation
  def update? = true

  private
    def refuse_installed = (refuse :offer_moved unless @offer.update?)

    def against = @against ||= registry.without(@name)
    def known = ->(_package) { false }

    def judged(folder)
      super.tap do |package|
        dependent, why = Declarative::Loader.new(against, folder.dirname).broken_by(package)&.first
        refuse :update_breaks, title: against.shown_title(dependent), why: why if dependent
        refuse_off(package)
      end
    end

    # One that is on stays on, so what it comes to need has to be on already: turning it on is asked apart.
    def refuse_off(package)
      on = Extension.on.pluck(:name)
      off = Brain::Extensions::Resolver.new([ *against.manifests, package.manifest ]).chain(@name, on: on - [ @name ]) - [ @name ] if on.include?(@name)
      refuse :update_needs, titles: off.map { against.shown_title(it) }.to_sentence if off.present?
    end

    def place(texts)
      refuse :install_digest unless Declarative::Package.digest_of(texts) == digest

      before, had = registry, row.content_digest
      Extension::Shelf.beside(@name, texts) do |folder|
        package, placed = told(judged(folder)), nil
        row.update_to(package, **pin) do |event|
          placed = event.id
          @set_aside = Extension::Shelf.set_aside(@name) if Extension::Shelf.there?(@name)
          Extension::Shelf.put(folder, @name)
          Extension::Shelf.exchange(package)
        end
        drop_the_old(had)
      rescue StandardError
        unless placed && Event.exists?(placed)
          take_back(folder)
          go_on_with(before)
        end
        raise
      end
    end

    # What Brain put there goes; a folder with something of his in it stays where it was set aside, and he is told where.
    def drop_the_old(had)
      return unless @set_aside && Extension::Shelf.digest_at(@set_aside) == had

      FileUtils.rm_rf(@set_aside)
      @set_aside = nil
    end

    # What was loaded is loaded again, with its words, which the new one's may have taken the place of.
    def go_on_with(before)
      Brain::Extensions.registry = before
      before.packages[@name]&.then { Extension::Shelf.exchange(it) }
    end
end
