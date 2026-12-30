# Início, the Cockpit (spec/04 §4, E-08; the owner's pick A of `inicio`): today's brief, what needs the owner, the three
# numbers, today and the next seven days, recent wins, the goals, the extensions' blocks and what the agent did alone.
# Read-only: the Cockpit computes every part and the brief's tags are looked up here, so the page renders without a
# query of its own.
class HomeController < ApplicationController
  phone_pages :show

  def show
    cockpit = Cockpit.new(review_queue: @shell&.review_queue)

    @numbers = cockpit.numbers
    @needs = cockpit.needs_you
    @needs_total = cockpit.needs_total
    @needs_unread = cockpit.needs_unread
    @agenda = cockpit.agenda
    @wins = cockpit.recent_wins
    @goals = cockpit.goals
    @done_alone = cockpit.done_alone
    @blocks = cockpit.blocks
    @brief = cockpit.brief
    @brief_text = AgentText.new(@brief.body) if @brief
  end
end
