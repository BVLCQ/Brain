# The live job that copies one document to the `Fontes` of its opportunity's folder on his Drive, or puts a copy in the trash (Doors::Copy), for an
# extension's door. It goes as a one-pager's does: the look before, always, and the look after, which decides.
#
# One yes asks for `Fontes` once, when there is none, and for the file once. When nothing says whether either was made, he is told, and his next yes shows
# it to him (`unsure`).
class Doors::Copy::Sending < Doors::Sending
  RUN, WORDS = "copy_send", "doors.copy.sending"

  class << self
    # Whether this file is one the door recorded as it created it: only that one goes to the trash.
    def created?(door, file) = Doors::Attempt.where(kind: Doors::Copy::KIND).written_there(door, [ file ]).any?

    # What would keep it from leaving now, before he is asked for a yes.
    def refuse_unready(setting, payload)
      refuse busy if busy
      Doors::AgentRun.refuse_unready(setting, Doors::Copy::KIND)
      return (refuse words(:unrecorded) unless created?(setting.door, payload["file"])) if payload["act"] == Doors::Copy::TRASH

      known = Doors::Copy::Standing.of(setting.door, *payload.values_at("code", "folder"))
      refuse words(:unsure_unshown) if !payload["unsure"] && (known.shelf_unsure? || known.copy(payload["original"]).unsure?)
      # Whoever asks for it, the document itself says whether it may go.
      reason = Doors::Copy::Document.of(payload["original"]).refusal
      refuse I18n.t(reason, scope: "doors.copy.refusals") if reason
      refuse words(:another) unless its_own?(payload)
    end

    # Whether what would go is that very original, which may go: its name, its type and all its text. The extension only says which one.
    def its_own?(payload)
      document = Doors::Copy::Document.of(payload["original"])
      document.refusal.nil? && document.fields.then { payload.slice(*it.keys) == it }
    end

    private
      def record_asked(setting, payload, **provenance) = setting.record_copy_asked(payload["code"], payload["original"], trash: payload["act"] == Doors::Copy::TRASH, **provenance)
  end

  private
    def act = copying? ? copy(look) : trash(look)
    def copying? = @payload["act"] == Doors::Copy::COPY
    def in_doubt = copying? ? :cut_short : :trash_unknown
    def same_sends = super.where("json_extract(arguments, '$.payload.original') = ?", @payload["original"])

    # What Brain knows now that he did not read before this yes, and that would have been said to him, keeps it too.
    def stands?(now)
      what = %w[ act root folder code original title name ] + (copying? ? %w[ type text ] : %w[ shelf file seal ])
      now.slice(*what) == @payload.slice(*what) && (!copying? || self.class.its_own?(@payload)) && (began? || (now.slice(*Doors::Copy::WARNINGS).to_a - @payload.to_a).empty?)
    end

    # By the ids they were created under too: Drive's search may not have them yet.
    def look_again = run(look: true, rest: @payload.merge(known_ids))
    def known_ids = { "shelf" => made(Doors::Copy::SHELF) || @payload["shelf"], "file" => made(Doors::Copy::KIND) || @payload["file"] }.compact
    def made(kind) = Doors::Attempt.where(approval: @approval, kind:).filter_map { it.report["written"]&.sole }.last

    def copy(seen)
      place = place_in(seen)
      return finish(place) if place.there?
      fail_with place.state unless place.state == "none"
      fail_with :unknown if asked?(Doors::Copy::KIND)

      shelf = place.shelf || create_shelf
      refuse_what_changed
      written = run(rest: @payload.merge("shelf" => shelf), more: true)
      seen = look_again
      fail_with :unknown unless seen.ok?

      place = place_in(seen)
      return finish(place) if place.there?
      fail_with place.state unless place.state == "none"
      written.ok? ? fail_with(:untrue) : raise(Run::Failure, "#{written.message} #{words(:unknown)}")
    end

    # The one `Fontes` this yes asks for: its id.
    def create_shelf
      fail_with :unknown_shelf if asked?(Doors::Copy::SHELF)

      refuse_what_changed
      created = run(turn: Doors::Copy::SHELF, more: true)
      return created.report["written"].sole if created.ok?

      # Whatever the agent said, a look tells what is there.
      seen = look_again
      place = place_in(seen) if seen.ok?
      fail_with place.state if place && place.state != "none"
      place&.shelf || raise(Run::Failure, "#{created.message} #{words(:unknown_shelf)}")
    end

    # What is there: a file that was there before, one that nobody confirmed the agent made, or the one Brain made. Right after Brain wrote it, what is in it
    # is what he approved, or he is told.
    def finish(place)
      return found(Doors::Copy::Standing.of(@door, *@payload.values_at("code", "folder")).copy(@payload["original"]).unconfirmed) unless self.class.created?(@door, place.id)
      return words(:still_there) unless asked?(Doors::Copy::KIND)

      fail_with :unread_text if place.seal.nil?
      place.seal == Doors::Copy.seal(@payload["text"]) ? words(:made) : fail_with(:differs)
    end

    def found(unconfirmed)
      return words(:already) if unconfirmed.nil?

      unconfirmed == "unconfirmed_same" ? words(unconfirmed) : fail_with(unconfirmed)
    end

    def trash(seen)
      reason = staying(seen)
      return words(:out) if reason == :gone
      fail_with reason if reason
      # It went once under this yes: one that is there now, he put back.
      fail_with :trash_unknown if began?

      refuse_what_changed
      written = run(more: true, rest: @payload.merge("size" => seen.report["files"].find { it["id"] == @payload["file"] }["size"]))
      seen = look_again
      fail_with :trash_unknown unless seen.ok?

      staying(seen) == :gone ? words(:out) : raise(Run::Failure, [ (written.message unless written.ok?), words(:still) ].compact.join(" "))
    end

    def place_in(seen) = known_ids.then { Doors::Copy.place(seen.report, shelf: it["shelf"], file: it["file"]) }
    def staying(seen) = Doors::Copy.staying(seen.report, @payload)
end
