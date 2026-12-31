# Starts the fake three-step job (P3-06) for development and live evidence, from the styleguide's Trabalho ao vivo. Its
# route exists only in development and test; test/static/dev_routes_test.rb proves production has none. In development
# each step pauses, so a person can watch it.
class Dev::RunsController < ApplicationController
  def create
    run = Run.start(:demo, arguments: { pause: Rails.env.development? ? 1.5 : 0 })
    redirect_to run_path(run)
  end
end
