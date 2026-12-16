# A proposal's page in Revisão (spec/04 §4–5), at its code in any accepted form (Nav.record_path): the queue's anatomy
# with its gate shown read-only, every field, and its history from the events, whatever its status. Read-only until
# P3-08 adds accepting and rejecting.
class ProposalsController < ApplicationController
  def show
    @proposal = Proposal.includes(:target, :into).find_by!(code: Codes.parse(params[:id]))
    @entry = ReviewQueue.new.entries([ @proposal.review_item ]).sole
    @events = @proposal.events.order(:id).to_a
  end
end
