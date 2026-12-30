# What a phone that is not in gets (ADR-0035 items 7, 8, 11 and 13): the field for the code, the number to compare, and that its access is
# over. It answers at the phone's door alone, and shows nothing of the owner's; the door writes the cookie.
class PhonesController < ApplicationController
  allow_unauthenticated_access
  # The page of who has no session has no token to give back: the door takes a write from this very address alone.
  skip_forgery_protection

  before_action { head :not_found unless visit }
  before_action(except: :refused) { redirect_to root_path, status: :see_other if visit.device&.let_in? }
  # All of the door comes from this machine's own address, so the count is the whole door's.
  PACE = ActiveSupport::Cache::MemoryStore.new
  rate_limit to: 10, within: 1.minute, by: -> { "door" }, with: -> { render_field :too_many, status: :too_many_requests }, store: PACE, only: :create

  layout "phone"

  # `espera` is in the address the number's page asks by itself. With no number any more, he refused it or its time went by.
  def show
    @number = visit.device&.number
    @problem = :over if @number.nil? && params[:espera]
  end

  def create
    if (visit.secret = Device.offer(params[:code].to_s, user_agent: request.user_agent))
      redirect_to phone_path, status: :see_other
    else
      render_field :refused, status: :unprocessable_content
    end
  end

  # Where the door sends a phone that was in and is not any more: taken away, or too long without use.
  def ended
  end

  # Where the door sends what a phone of his may not ask for (Phone::Door).
  def refused
    resume_phone(visit)
    refuse_to_a_phone
  end

  private
    def visit = request.env[PhonePortGuard::VISIT]

    def render_field(problem, status:)
      @problem = problem
      render :show, status:
    end
end
