# Privacidade (H-06): what memory sends out as set, and the egress register, the newest calls first.
class Configurations::PrivacyController < Configurations::BaseController
  LIMIT = 100

  def show
    @egress = MemorySetup.current.egress
    @entries = EgressEntry.order(created_at: :desc, id: :desc).limit(LIMIT).to_a
    @remote_count = EgressEntry.remote.allowed.where(created_at: 30.days.ago..).count
  end
end
