# How a send changes the names (Doors::Folder::Sending): it looks, acts once, and looks again. Any name that is not the one he read stops all of it.
module Doors::Folder::Renaming::Steps
  private
    def renaming? = Doors::Folder::Renaming.act?(@payload["act"])
    def free? = Doors::Folder::Renaming.free?(@payload)

    def follow(seen)
      names = names_in(seen)
      return words(:names_read) if Doors::Folder::Renaming.reading?(@payload)
      return followed if all_new?(names)

      # It was asked for once by this send: what the look says is what became of it.
      fail_with names.values.any? { it["is"] == Doors::Folder::Renaming::OTHER } ? :names_neither : :names_asked_once if began?
      fail_with :names_his if names.values.any? { it["is"] == Doors::Folder::Renaming::OTHER }

      refuse_what_changed
      written = run(more: true)
      seen = look_again
      fail_with :names_unknown unless seen.ok?

      after = names_in(seen)
      fail_with :mark_changed unless [ names, after ].map { |all| all.transform_values { it["done"] } }.uniq.one?
      return followed(written:) if all_new?(after)

      is = after.values.pluck("is")
      not_done(written, is.include?(Doors::Folder::Renaming::OTHER) ? :names_neither : (is.include?(Doors::Folder::Renaming::NEW) ? :names_half : :names_still))
    end

    # What the look says of each name, once the folder is the very one, where it was, with its one-pager inside.
    def names_in(seen)
      fail_with :out_already if gone?(seen)

      place = place_in(seen)
      fail_with Doors::Folder::Closing::Steps::PLACES.fetch(place.state) unless place.state == "there" && place.id == folder
      names = seen.report["names"]
      fail_with(began? ? :page_since : :page_left) unless names.values.all? { it["here"] }
      names
    end

    def all_new?(names) = names.values.all? { it["is"] == Doors::Folder::Renaming::NEW }

    # Who changed them: the agent, which said so; nobody Brain can name, once it was asked for; or somebody before that.
    def followed(written: nil)
      left = known.names.left.values_at(*@payload["things"].pluck("id"))
      words(written&.ok? ? :names_changed : (left == @payload["things"].pluck("name") ? :names_unconfirmed : :names_already))
    end
end
