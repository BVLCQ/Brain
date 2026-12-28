# How a send closes a folder (Doors::Folder::Sending): it looks, acts once under a yes, and looks again, and only what the looks found is said. Nobody
# is there to be asked again, so what is not as he approved it stops it.
module Doors::Folder::Closing::Steps
  # What is said of a folder that is not simply where it was: `there` is another one in its place.
  PLACES = { "there" => :closing_other, "many" => :closing_many, "moved" => :closing_moved, "none" => :closing_none }.freeze

  private
    def closing? = Doors::Folder::Closing.act?(@payload["act"])
    def names? = @payload["act"].in?(Doors::Folder::Closing::NAMES)
    def folder = @payload["folder"]
    def doubt = names? ? :names_unknown : :trash_unknown

    def close(seen)
      return out(seen) if gone?(seen)

      place = place_in(seen)
      fail_with PLACES.fetch(place.state) unless place.state == "there" && place.id == folder

      case @payload["act"]
      when Doors::Folder::LIST then listed(seen)
      when Doors::Folder::CLOSE then bin(seen)
      else rename(seen)
      end
    end

    def gone?(seen) = Doors::Folder::Closing.out(seen.report, folder).present?

    # A folder that is out: put there since Brain asked for it, or by somebody else.
    def out(_seen)
      trashed = known.trashed
      return words(:out_already) if trashed.nil? || trashed.id != folder
      return words(:out_for_good) if trashed.gone
      return words(:out_still) if @payload["act"] == Doors::Folder::LIST

      words(trashed.confirmed ? :out_whole : :out_unconfirmed)
    end

    def listed(seen)
      inside = seen.report["inside"]
      inside.empty? ? words(:listed_none) : words(:listed, count: inside.size)
    end

    def bin(seen)
      # It was asked for once under this yes: one that is there now was not taken, or he put it back.
      fail_with :asked_once if began?
      fail_with :inside_changed unless seen.report.values_at("name", "inside") == @payload.values_at("name", "items")

      refuse_what_changed
      written = run(more: true)
      seen = look_again
      fail_with :trash_unknown unless seen.ok?

      gone?(seen) ? out(seen) : not_done(written, :still)
    end

    def rename(seen)
      return renamed if as_asked?(seen)

      fail_with(began? ? :page_since : :page_left) if marks(seen).value?(nil)
      fail_with :asked_once if began?

      refuse_what_changed
      written, before = run(more: true), bare(seen)
      seen = look_again
      fail_with :names_unknown unless seen.ok?
      return out(seen) if gone?(seen)

      fail_with :folder_since if marks(seen).empty?
      fail_with :page_since if marks(seen).value?(nil)
      fail_with :names_other unless bare(seen) == before
      as_asked?(seen) ? renamed(written:) : not_done(written, marks(seen).value?(@payload["act"] == Doors::Folder::DONE) ? :names_half : :names_still)
    end

    def marks(seen) = Doors::Folder::Closing.marks(seen.report)
    def bare(seen) = Doors::Folder::Closing.bare(seen.report)
    def as_asked?(seen) = marks(seen).values.all?(@payload["act"] == Doors::Folder::DONE)

    # Who changed the names: the agent, which said so; nobody Brain can name, once it was asked for; or somebody before that.
    def renamed(written: nil)
      if @payload["act"] == Doors::Folder::REOPEN
        words(written&.ok? ? :reopened : (written || began? ? :reopened_unconfirmed : :reopened_already))
      else
        put = known.put.values_at(*@payload["things"])
        words(put.include?(false) ? :done_unconfirmed : (put.any? ? :done : :done_already))
      end
    end

    def not_done(written, why) = raise(Run::Failure, [ (written.message unless written.ok?), words(why) ].compact.join(" "))

    # What Brain knows with this look read.
    def known = Doors::Folder::Standing.of(@door, *@payload.values_at("root", "code"))
end
