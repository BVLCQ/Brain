# Linha do tempo (spec/04 §4, K-03; the owner's pick D of `linha`, with his change): the last 90 days by day, filtered
# by kind, project and person from a column beside them. Each filter lists only what still has an item under the
# filters above it, so the people filter never offers someone with no item. Timeline::Page computes it all.
class TimelinesController < ApplicationController
  phone_pages :show

  # The filters' names in the address.
  PARAMS = { kind: :tipo, project: :projeto, person: :pessoa }.freeze

  def show
    @page = Timeline::Page.new(**PARAMS.transform_values { params[it] })
    @days = @page.days
    @facets = @page.total.positive? ? @page.facets : []
  end
end
