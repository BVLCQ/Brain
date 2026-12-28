module OpportunityDrive
  # `opportunity_drive.show`: what Brain knows of each opportunity's folder, and what each yes would do now, with the digest an agent that
  # relays him has to name.
  class ShowFolders
    class << self
      def call(params)
        entries = params["code"] ? [ Entry.find!(params["code"]) ] : Entry.all
        { "root" => Brain::Extensions::Drive.root(Entry::DOOR)&.url, "auto_sync" => Sync.new.then { { "state" => it.state, "ended_by" => it.why, "next" => (it.missing if it.on?) }.compact }, "folders" => entries.map { shown(it) } }
      end

      private
        def shown(entry)
          { "code" => entry.code, "title" => entry.title, "state" => entry.state, "made_by_brain" => entry.mine, "unsure" => entry.unsure, "url" => entry.folder.url,
            "seen_at" => entry.folder.seen_at&.iso8601, "make" => yes(entry.making), "remove" => yes(entry.removing) }
        end

        def yes(plan)
          plan && { "digest" => plan.digest, "does" => plan.lines.map(&:to_s), "trouble" => plan.trouble }
        end
    end
  end
end
