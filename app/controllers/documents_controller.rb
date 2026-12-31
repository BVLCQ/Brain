# Documentos and the reader (spec/04 §4, E-16, E-17; the owner's picks B of `documentos` and C of `leitor`). The list
# opens on the inbox, with every original, found by words and filters (Original::Finder, P3-17), on its other tab; an original
# opens in the reader at its code, on the tab the address names (`aba`). The writes (P3-12b) are the note's (`n`), the discard's
# (`x`, the reason gate), and Marcar como visto one (`s`) or all (`t`) with the news block; Original::Listing and
# Original::Reading read every part, in the same number of queries for any number of originals. Both pages and the
# file's actions are the owner's alone until their JSON faces declare presences (B-12).
class DocumentsController < ApplicationController
  phone_pages :index, :show

  TABS = %w[ caixa todos ].freeze

  def index
    load_page
  end

  def show
    load_reading(params[:id], tab: params[:aba])
    # The list he opened it from, for "← Documentos": a choice read as the list's own address is, so it leads nowhere else.
    @came_from = Original::Finder::Choice.of(params) if params[:lista] == "todos"
  end

  private
    def load_reading(code, tab:)
      @reading = Original::Reading.new(code, tab:)
      @dump_active = InboxDump.active
      # The card is the dump's news while it runs and an hour past its end; an older one is the caixa's alone.
      @inbox_dump = @dump_active || InboxDump.ended_within(InboxDump::NEWS_WINDOW)
    end

    def load_page
      listing = Original::Listing.new

      @tab = params[:aba].presence_in(TABS) || TABS.first
      @counts = listing.counts
      @tab == "todos" ? @finder = Original::Finder.new(params).load : @rows = listing.inbox
      @unseen_count = listing.unseen_count
      @unseen = listing.unseen if @tab == "caixa"
      @inbox_dump, @dump_active = InboxDump.last, InboxDump.active if @tab == "caixa"
      @drop_report = Original::Drop::Report.take(flash[:drop_report])
    end

    # What the note's dialog (`n`) opens over, and where a refusal puts it back (Formable).
    def render_page(status)
      load_page
      render :index, status:
    end
end
