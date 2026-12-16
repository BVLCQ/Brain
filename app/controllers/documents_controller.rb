# Documentos and the reader (spec/04 §4, E-16, E-17; the owner's picks B of `documentos` and C of `leitor`). The list
# opens on the inbox, with every original, the newest first and filtered by kind, on its other tab; an original opens in
# the reader at its code, on the tab the address names (`aba`). Read-only until P3 adds sending, processing and
# discarding: Original::Listing and Original::Reading read every part, in the same number of queries for any number of
# originals. Both pages and the file's actions are the owner's alone until their JSON faces declare presences (B-12).
class DocumentsController < ApplicationController
  require_owner

  TABS = %w[ caixa todos ].freeze

  def index
    listing = Original::Listing.new(kind: params[:tipo])

    @tab = params[:aba].presence_in(TABS) || TABS.first
    @kind = listing.kind
    @counts = listing.counts
    @kinds = listing.kinds
    @rows = @tab == "todos" ? listing.all : listing.inbox
    @total = listing.total if @tab == "todos"
  end

  def show
    @reading = Original::Reading.new(params[:id], tab: params[:aba])
  end
end
