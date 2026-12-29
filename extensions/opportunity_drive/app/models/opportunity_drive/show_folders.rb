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
            "seen_at" => entry.folder.seen_at&.iso8601, "make" => yes(entry.making), "remove" => yes(entry.removing), "closing" => closing(entry), "rename" => rename(entry),
            **(entry.trashed ? { "one_pager" => nil, "sources" => nil } : { "one_pager" => page(entry.one_pager), "sources" => sources(entry.copies) }) }
        end

        # A folder in the trash took its one-pager and its copies with it.
        def closing(entry)
          known = entry.closing or return
          { "done" => known.done, "in_trash_until" => entry.trashed&.until&.iso8601, "confirmed" => (entry.trashed ? entry.trashed.confirmed : known.confirmed), "put_aside" => entry.aside?,
            "close" => yes(entry.to_close), "reopen" => yes(entry.to_reopen) }
        end

        # `whose` says if the names it changes are Brain's, or if somebody gave them, in which case only his yes to those puts Brain's over them (`over`).
        def rename(entry)
          known = entry.renaming or return
          { "whose" => known.whose, "unshown" => known.unshown, "apply" => yes(entry.to_rename), "over" => yes(entry.to_rename_over), "back" => yes(entry.to_rename_back) }
        end

        # What would be written comes with the Detalhamento, so `opportunity_drive.page_make` says it, and its digest; and so does `opportunity_drive.page_suggest` of a suggestion.
        def page(one_pager)
          { "state" => one_pager.state, "linked" => one_pager.linked, "linked_elsewhere" => one_pager.linked_elsewhere, "made_by_brain" => one_pager.mine, "unsure" => one_pager.unsure, "url" => one_pager.url,
            "seen_at" => one_pager.page.seen_at&.iso8601, "may_be_made" => one_pager.offered?, "sync" => yes(one_pager.syncing), "lacking" => one_pager.lacking, "add_rows" => yes(one_pager.adding), "barred" => one_pager.barred, "apart" => one_pager.apart.map { it.to_h.stringify_keys },
            "may_suggest" => one_pager.suggestible?, "suggestions" => one_pager.suggestions.map { { "text" => it.text, "state" => it.state, "changed_beside" => it.apart, "left_at" => it.at.iso8601 } }, "look_at_suggestions" => yes(one_pager.looking), "remove" => yes(one_pager.removing) }
        end

        # What would go is said by `opportunity_drive.copy_make` and `opportunity_drive.copy_remove`, with its digest.
        def sources(copies)
          { "state" => copies.state, "url" => copies.url, "never_go" => copies.kept, "documents" => copies.all.map do |copy|
            { "code" => copy.original, "file" => copy.label, "state" => copy.state, "made_by_brain" => copy.mine, "as_left" => copy.as_left, "differs" => copy.differs, "unsure" => copy.unsure, "unconfirmed" => copy.unconfirmed, "url" => copy.url, "seen_at" => copy.seen_at&.iso8601,
              "may_be_copied" => copies.offered?(copy), "why_not" => copy.refusal }
          end }
        end

        def yes(plan)
          plan && { "digest" => plan.digest, "does" => plan.lines.map(&:to_s), "trouble" => plan.trouble }
        end
    end
  end
end
