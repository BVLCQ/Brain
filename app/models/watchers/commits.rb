# The app-side git watcher (G-07; P4-09 part B; ADR-0021 item 1): after a repository's fetch, the new commits on its
# default branch whose subject cites a task's or a deliverable's code become `pr_merged` signals, each acted through the
# same commands' own methods — `Task#close` and `Deliverable#mark("feito")` — so the autonomy policy answers it as if
# the agent had read the commit: a watched task (G-10), a task the owner kept open (D-11) or one already closed, and a
# deliverable his own word stands on, take no change and record no signal, and one record's refusal never fails the
# fetch. A commit on another branch — the read was not the remote's default (`origin/HEAD`), so the work is pushed but
# unmerged — is no signal; nor is a code the message only quotes, nor a legacy or lowercase form, which prose types too
# loosely to cite with. The commit's words are untrusted: it closes only a code it cites for real, and every face
# renders its text escaped, never `html_safe`.
module Watchers
  class Commits
    # A task's or a deliverable's code in its current form (C-04), as a word: not inside a longer token, nothing stuck
    # to it but punctuation. A bare `PROJ-3` is the project's, which cites no deliverable.
    CODE = /(?<![\w-])(TASK-\d+|PROJ-\d+(?:\.\d+)?)(?!\w)/
    # What counts as a quote around a mention: straight or curly double quotes and guillemets, and the curly singles.
    # A straight apostrophe is no quote, or English contractions would hide codes.
    QUOTED = /(["“”«»]).*?\1|‘.*?’/m
    # A revert is no signal (Q-42's default): the git client's own words — `Revert "…"`, `Reverte "…"`, `Reverte «…»`,
    # `Reverte ‘…’` — take back what that commit did, and Brain holds no row of what was taken back. A subject that
    # merely holds the word elsewhere ("Reverter o panetone (TASK-0908)") cites as any commit does.
    REVERTED = /\A\s*reverte?\s*["“«‘]/i

    class << self
      # The codes `subject` cites: what the text outside quotes holds, each once.
      def citations(subject)
        subject.to_s.gsub(QUOTED, "").scan(CODE).map(&:first).uniq
      end

      # Acts on one repository's fetch event: the commits it lists when the read was the default branch (the event keeps
      # `default`), one commit at a time, so a refusal costs one cited record and never the fetch. A revert cites
      # nothing: it takes back, and there is nothing here to take back.
      def watch(event)
        return unless event.particulars["default"]

        event.particulars["commits"].to_a.each do |commit|
          next if REVERTED.match?(commit["subject"].to_s)

          act_on(commit, event)
        end
      end

      private
        def act_on(commit, fetch)
          codes = citations(commit["subject"])
          codes.grep(/\ATASK-/).each { close(commit, fetch, it) }
          codes.grep(/\APROJ-\d+\.\d+\z/).each { mark(commit, fetch, it) }
        end

        # The close `actions.close` makes, on the signal the commit is: signal and change in one transaction
        # (`Evidence.recording`), so a refused close leaves no signal behind (ADR-0021 item 2). Its own savepoint inside
        # the fetch's write: a refusal rolls this attempt back alone and the fetch goes on; anything else crashes the
        # fetch, whose transaction rolls the cursor back, so the next fetch lists the tip again. The watcher says only
        # what it read: the how names the commit, and it invents no outcome, no win.
        def close(commit, fetch, code)
          task = Task.find_by(code: Codes.parse(code))
          return unless task

          Task.transaction(requires_new: true) do
            Evidence.recording(signal(commit, fetch), prov: "observado", source: fetch.source) do |recorded|
              task.close(how: commit_how(commit), evidence: recorded, prov: "observado", source: fetch.source)
            end
          end
        rescue Brain::Error
          nil
        end

        # The done mark `plan.set_deliverable` makes. A done mark that changes nothing records nothing, its signal
        # included: an hourly Auto-sync that sees the same merged commit again adds nothing.
        def mark(commit, fetch, code)
          deliverable = Deliverable.find_by(code: Codes.parse(code))
          return unless deliverable && !deliverable.marked?("feito")

          Deliverable.transaction(requires_new: true) do
            Evidence.recording(signal(commit, fetch), prov: "observado", source: fetch.source) do |recorded|
              deliverable.mark("feito", signal: recorded, how: commit_how(commit), prov: "observado", source: fetch.source)
            end
          end
        rescue Brain::Error
          nil
        end

        # The signal the commit is: local git Brain read itself (G-04), so no original holds it — the details name it,
        # and the fetch's snapshot keeps the read (ADR-0021 item 3).
        def signal(commit, fetch)
          { kind: "pr_merged", original: nil, quote: nil, details: { "repository" => fetch.particulars["name"],
            "branch" => fetch.particulars["branch"], "commit" => commit["sha"] } }
        end

        def commit_how(commit)
          I18n.t("watchers.how_commit", subject: commit["subject"].to_s)
        end
    end
  end
end
