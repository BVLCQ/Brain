# A refusal often quotes what was asked: the name nobody answers to, the path that cannot be brought. Rails logs the message of
# every error a `rescue_from` handles, at `info`, which is production's level, so what `filter_parameters` keeps out of the
# request's line came back in the next one. Here, for every controller and both faces (an MCP call runs the same action), a
# refusal is logged by its class and its place; whoever asked has the message in the answer. The message of any other
# error, which is the program's own, stays.
module RefusalsOutOfTheLog
  def rescue_from_callback(event)
    case error = event.payload[:exception]
    when Brain::Error, ActiveRecord::RecordInvalid
      info { "rescue_from handled #{error.class} - #{error.backtrace&.first&.delete_prefix("#{Rails.root}/")}" }
    else
      super
    end
  end
end

ActiveSupport.on_load(:action_controller) { ActionController::LogSubscriber.prepend RefusalsOutOfTheLog }
