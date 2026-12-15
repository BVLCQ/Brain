# Signs the demo owner in, for development and live evidence (docs/engineering/live-testing.md §3). Its route exists
# only in development and test; test/static/dev_routes_test.rb proves production has none.
class Dev::SessionsController < ApplicationController
  allow_unauthenticated_access

  def create
    start_owner_session
    redirect_to "/"
  end
end
