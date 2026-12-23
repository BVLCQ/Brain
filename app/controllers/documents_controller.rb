# Documentos and the reader (spec/04 §4, E-16, E-17; the owner's picks B of `documentos` and C of `leitor`). The list
# opens on the inbox, with every original, the newest first and filtered by kind, on its other tab; an original opens in
# the reader at its code, on the tab the address names (`aba`). Read-only until P3 adds sending, processing and
# discarding: Original::Listing and Original::Reading read every part, in the same number of queries for any number of
# originals. Both pages and the file's actions are the owner's alone until their JSON faces declare presences (B-12).
class DocumentsController < ApplicationController
  TABS = %w[ caixa todos ].freeze

  def index
    listing = Original::Listing.new(kind: params[:tipo])

    @tab = params[:aba].presence_in(TABS) || TABS.first
    @kind = listing.kind
    @counts = listing.counts
    @kinds = listing.kinds
    @rows = @tab == "todos" ? listing.all : listing.inbox
    @total = listing.total if @tab == "todos"
    @inbox_dump, @dump_active = InboxDump.last, InboxDump.active if @tab == "caixa"
    @drop_report = Original::Drop::Report.take(flash[:drop_report])
  end

  def show
    @reading = Original::Reading.new(params[:id], tab: params[:aba])
    @dump_active = InboxDump.active
    # The card is the dump's news while it runs and an hour past its end; an older one is the caixa's alone.
    @inbox_dump = @dump_active || InboxDump.ended_within(InboxDump::NEWS_WINDOW)
  end
end
