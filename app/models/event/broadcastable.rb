# Live updates (E-13, spec/04 §7): every domain change writes its event in the change's own transaction (ADR-0001), so
# the event's commit is the one moment every screen can hear about it, whoever wrote it: the owner, an agent through
# the CLI or MCP, an Auto-sync run or an extension. Once committed, the owner's open pages get two Turbo Streams:
#
# - the entry, prepended to the activity drawer's list (E-10), rendered from the same partial the drawer loads, so the
#   agent's words in it are escaped like everywhere else;
# - a page refresh, which morphs the open page into its fresh render, so its counts, cards and badges follow.
#
# Both go out at once, not through a job: a write from a short-lived process (a CLI run, a script) exits before a
# debounced job would fire, and the browser already gathers a burst of refreshes into one (Turbo's 150 ms). Bulk
# writes keep quiet: an import's events (actor `import`, one per Brain 2 ledger line) send nothing, and the import
# refreshes once after its commit (Brain::Extensions::CoreImport.finish); the demo wraps itself in
# `Event.suppressing_turbo_broadcasts`, then refreshes once.
# The stream is the owner's alone: only his session opens the socket (ApplicationCable::Connection).
module Event::Broadcastable
  extend ActiveSupport::Concern

  STREAM = :owner_pages

  included do
    after_create_commit :broadcast_live, unless: :imported?
  end

  class_methods do
    # One refresh for the open pages after a write that kept quiet: an import, the demo.
    def broadcast_refresh
      Turbo::StreamsChannel.broadcast_refresh_to(STREAM) unless suppressed_turbo_broadcasts?
    end
  end

  private
    def imported?
      actor_kind == "import"
    end

    # The change is already committed: a socket that fails is reported, never raised to the writer, who would take a
    # saved change for a failed one and write it again.
    def broadcast_live
      broadcast_prepend_to STREAM, target: "activity_list", partial: "activities/entry", locals: { event: self, live: true }
      broadcast_refresh_to STREAM
    rescue => error
      Rails.error.report(error, handled: true, context: { event: id })
    end
end
