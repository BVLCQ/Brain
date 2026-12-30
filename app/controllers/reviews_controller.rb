# Revisão (spec/04 §4–5, E-09; the owner's pick A of `revisao`, "Lista com o item atual aberto"): the one queue, filtered
# by kind, with the item the address names (or the first) open in full with its decision, the others one
# line each. The counts stay the whole queue's. Its writes (P3-08) are the controllers of each item's decision, and the
# batch accept (Reviews::BatchAcceptancesController).
class ReviewsController < ApplicationController
  phone_pages :index

  def index
    queue = (@shell&.review_queue || ReviewQueue.new).of_kind(kind)

    @filter = params[:tipo].presence
    @kinds, @filters = queue.kinds, queue.filters
    @counts = queue.counts
    @total = queue.total
    @unread = queue.unread
    @entries = queue.entries
    @open = @entries.find { it.item.code == open_code } || @entries.first
  end

  private
    # The item the address names, in any accepted form of its code (`prop-904`, `R-904`); a pair's key as it is.
    def open_code
      @open_code ||= params[:item].to_s.then { Codes.parse(it) || it }
    end

    # The kind the address's `tipo` names; one it does not know is no page.
    def kind
      if params[:tipo].present?
        ReviewQueue.new.filters.key(params[:tipo]) || raise(ActiveRecord::RecordNotFound, "no review kind #{params[:tipo]}")
      end
    end
end
