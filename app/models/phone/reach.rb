# How far a phone he let in reaches (ADR-0035 items 9 and 10). It keeps no list: the route says which action an address is, and the action
# says whether it is open to a phone (Authentication.open_to_a_phone?), a command by its own word (`phone:`) and a page by its
# controller's (`phone_pages`). So the door and the act answer by one source, and what says nothing is closed.
module Phone::Reach
  # An address with nothing in it that two readers could read in two ways: no `%`, no empty segment and none that begins with a dot.
  PLAIN = %r{\A/(?:[\w-]+(?:\.[\w-]+)*(?:/[\w-]+(?:\.[\w-]+)*)*)?\z}

  # `:device` for what a phone may ask for, `:computer` for what is Brain's and only the computer's, and nil for no address of Brain's.
  def self.of(verb, path)
    if (routed = route(verb, path))
      action = routed.fetch(:action)
      controller = "#{routed.fetch(:controller).camelize}Controller".constantize
      controller.open_to_a_phone?(action, verb:, params: routed) ? :device : :computer if controller <= ApplicationController
    end
  end

  def self.route(verb, path)
    Rails.application.routes.recognize_path(path, method: verb) if PLAIN.match?(path) && verb.in?(ActionDispatch::Request::HTTP_METHODS)
  rescue ActionController::RoutingError
    nil
  end
  private_class_method :route
end
