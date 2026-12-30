class ApplicationController < ActionController::Base
  include Authentication
  include Commandable
  include Gateable

  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # A form's token is of the session at the computer, and of the device at the phone's door.
  self.csrf_token_storage_strategy = Phone::FormTokens.new

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  before_action :set_shell, if: :framed?
  before_action :tell_a_phone, if: -> { Current.from_a_phone? && framed? && request.get? && request.headers["X-Sec-Purpose"] != "prefetch" }
  before_action :read_extension_views
  around_action :press_once, if: -> { Current.from_a_phone? && !request.get? && params[:authenticity_token].present? }
  # After the frame, which reads a lot and decides nothing, and before what a controller loads for its act (Gateable).
  around_action :hold_gate, if: :gated_command?
  # Declared first, so it runs last: what the redirect says is whole by then.
  after_action :keep_what_a_phone_is_told, if: -> { Current.from_a_phone? && response.redirect? }
  after_action :offer_undo, if: :offer_undo?

  private
    # The toast of a write the owner made offers Desfazer for what the request recorded (E-11), which a redirect carries
    # to the next page in the flash. It is offered only when every event of the request takes an undo: one that does not
    # (a Saúde fix with no inverse) is a toast with no button, and its reason is in the drawer, never half of a change.
    # Nor is it offered for more events than one undo takes together: the button would only be refused. The approval a gate
    # took is no part of it: it was spent by the act, which is what comes back, and the record of his yes stays (#374).
    def offer_undo
      ids = undo_event_ids
      events = Event.where(id: ids).order(:id).to_a
      changes = events - Event.spent_approvals(events)
      if changes.size.between?(1, Event::Undoable::TOGETHER_MAX + 1) && events.size == ids.size && Event.undo_states(changes, ignoring: ids).values.all?(:undoable)
        flash[:undo] = changes.map(&:id)
      end
    end

    # The phone's door lets no session through, so what a redirect says to a phone waits in Phone::Said for that phone's next page.
    def keep_what_a_phone_is_told
      Phone::Said.keep(Current.device, flash.to_h)
    end

    def tell_a_phone
      *@said_before, last = Phone::Said.take(Current.device)
      last&.each { |kind, words| flash.now[kind] = words }
    end

    # The second press of one whose answer never got to the phone leads where the first led (Phone::Pressed). With Brain still at the first
    # the answer is empty, which a page takes for none: it says so, and he presses again.
    def press_once
      press = Digest::SHA256.digest([ request.path, request.request_parameters.to_query ].join("?"))
      led = Phone::Pressed.once(Current.device, press) do
        yield
        response.location if response.redirect?
      end
      return if performed?

      led == :busy ? render(html: "", status: :service_unavailable) : redirect_to(led, status: :see_other)
    end

    # The events the toast's Desfazer takes back: what the request recorded, unless a controller knows that one inverse
    # takes back more than its own event (a merge's undo reopens the duplicate it dropped).
    def undo_event_ids
      Current.recorded_event_ids.uniq
    end

    def offer_undo?
      Current.presence == "owner" && request.format.html? && response.redirect? && flash[:notice].present? && Current.recorded_event_ids.any?
    end

    # The extensions' own views, which the Core renders in its pages, blocks, tabs and panels (spec/11 §3, P2-12).
    def read_extension_views
      resolvers = Brain::Extensions.registry.view_resolvers
      append_view_path(resolvers) if resolvers.any?
    end

    # The frame around the owner's pages (spec/04 §3), built here so the layout never queries. A Turbo Frame answer and
    # a page outside the session get none.
    def set_shell
      @shell = Shell.new(path: request.path)
    end

    def framed?
      request.format.html? && !turbo_frame_request? && Current.presence == "owner"
    end
end
