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

# An error no page answers is written with its message by the middleware that answers for it, and so are its causes. A refusal's
# goes from there too, and that of a request Rails could not read (a malformed JSON, a bad `%`, bytes that are no text), which
# quotes the request; and with either, what each of its causes says.
module RefusalsOutOfTheErrorLog
  private
    def compose_exception_message(wrapper)
      said = [ wrapper, *wrapper.wrapped_causes ].drop_while { !quotes?(it.unwrapped_exception) }.map(&:message)

      super.map { |line| said.reduce(line.to_s) { |kept, message| kept.sub("(#{message})", "([FILTERED])") } }
    end

    def quotes?(error)
      case error
      when Brain::Error, ActiveRecord::RecordInvalid, ActionController::BadRequest, ActionDispatch::Http::Parameters::ParseError then true
      end
    end
end

ActionDispatch::DebugExceptions.prepend RefusalsOutOfTheErrorLog
