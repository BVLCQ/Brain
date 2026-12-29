# Live updates (E-13, spec/04 §7): every domain change writes its event in the change's own transaction (ADR-0001), so
# the event's commit is the one moment every screen can hear about it, whoever wrote it: the owner, an agent through
# the CLI or MCP, an Auto-sync run or an extension. Once committed, the owner's open pages get two Turbo Streams:
#
# - the entry, prepended to the activity drawer's list (E-10), rendered from the same partial the drawer loads, so the
#   agent's words in it are escaped like everywhere else, and the entries it changes (an undone one, a Desfazer that no
#   longer holds) replaced in place;
# - a page refresh, which morphs the open page into its fresh render, so its counts, cards and badges follow.
#
# Both go out at once, not through a job: a write from a short-lived process (a CLI run, a script) exits before a
# debounced job would fire, and the browser already gathers a burst of refreshes into one (Turbo's 150 ms). Bulk
# writes keep quiet: an import's events (actor `import`, one per Brain 2 ledger line) send nothing, and the import
# refreshes once after its commit (Brain::Extensions::CoreImport.finish); the demo wraps itself in
# `Event.suppressing_turbo_broadcasts`, then refreshes once.
# A live job's steps keep quiet too (QUIET): each step's journal is machinery, which the run's page follows on the run's
# own stream (Run, live_job), and the drawer tells only that a job started, stopped on an error, was retried, resumed,
# canceled or ended (spec/04 §6).
# A page that could not hear one of these, or whose refresh Turbo dropped, asks what it missed (OwnerPagesChannel), against
# `last_heard`.
# The stream is the owner's alone: only his session opens the socket (ApplicationCable::Connection). His phone's pages follow a stream
# of their own, with the refresh and never an entry: the drawer is not among what a phone reads (ADR-0035 item 9).
module Event::Broadcastable
  extend ActiveSupport::Concern

  STREAM = :owner_pages
  PHONE_STREAM = :phone_pages

  # The actions the activity drawer leaves out, as it lists and as it hears.
  QUIET = %w[ run_step_started run_step_done ].freeze

  included do
    scope :audible, -> { where.not(action: QUIET) }

    after_create_commit :broadcast_live, unless: :quiet?
  end

  class_methods do
    # The last event the open pages follow, those of a bulk write that kept quiet too: what a page was drawn with, to be
    # compared and never read. Its moment goes with its id, since a restore brings a database whose ids start over from
    # an older one. `except` leaves some out, by id.
    def last_heard(except: [])
      audible.where.not(id: except).order(id: :desc).pick(:id, :created_at)&.then { |id, at| "#{id}-#{at.strftime("%s%6N")}" }.to_s
    end

    # One refresh for the open pages after a write that kept quiet: an import, the demo.
    def broadcast_refresh
      [ STREAM, PHONE_STREAM ].each { Turbo::StreamsChannel.broadcast_refresh_to(it) } unless suppressed_turbo_broadcasts?
    end
  end

  private
    def quiet?
      actor_kind == "import" || QUIET.include?(action.to_s)
    end

    # The entries this one changes in the drawer, which stays open as it is (data-live-keep): the event it undoes, which
    # now says so, and the last few of the same record that have an undo, whose Desfazer this change takes away or an undo
    # gives back (E-11); and the approval a door ran under, which a run that ended well has spent (#374).
    def entries_changed_by_this
      earlier = eventable_id ? Event.where(eventable_type:, eventable_id:).where(id: ...id).order(id: :desc).limit(5).select(&:undo_declared?) : []
      approval = eventable.approval&.events&.where(action: "approval_granted") if eventable_type == "Doors::Attempt"
      [ undoes_event, *earlier, *approval ].compact.uniq
    end

    # A socket that fails keeps no extension from hearing of the event. The entries are the computer's, so they are drawn as it reads
    # them when the act came from a phone too.
    def broadcast_live
      AfterCommit.contain("the live update of Event ##{id}") do
        Current.set(via: Current.from_a_phone? ? "ui" : Current.via) do
          broadcast_prepend_to STREAM, target: "activity_list", partial: "activities/entry", locals: { event: self, live: true }
          entries_changed_by_this.each { it.broadcast_replace_to STREAM, partial: "activities/entry", locals: { event: it, live: true } }
        end
        [ STREAM, PHONE_STREAM ].each { broadcast_refresh_to it }
      end
    end
end
