# The stream of the owner's pages (Event::Broadcastable::STREAM), and what catches a page up with it (E-13, spec/04 §7).
# A page carries the last event it was drawn with (Shell#seen). It names it here when its stream confirms, when a page or
# a submit of his is over and when the tab is shown (live_controller), and is told to refresh when the events have moved on
# since. The page asks after the confirmation, so between this look and the broadcasts that follow no event is missed. It
# travels on the socket that is open anyway: a page that missed nothing costs one short message and one row read.
class OwnerPagesChannel < Turbo::StreamsChannel
  def catch_up(data)
    transmit self.class.turbo_stream_refresh_tag unless data["seen"] == Event.last_heard
  end
end
