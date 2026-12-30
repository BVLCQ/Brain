# What a page's face leaves to Rails (Commandable#render_error) is a refusal, never a fault: with no word on it Rails takes any
# error it does not know for a 500, and the page would say that something went wrong in Brain. Each of F-06's codes answers its
# own status where there is a page for it (public/), and the one of a refused change where there is none. By name: the classes
# are reloaded in development.
ActionDispatch::ExceptionWrapper.rescue_responses.merge!(
  "Brain::Error::Usage" => :bad_request, "Brain::Error::NotFound" => :not_found,
  **%w[ Validation DiskRefused Ambiguous DuplicateSuspected ForbiddenPresence GateRequired DoorClosed ].to_h { [ "Brain::Error::#{it}", :unprocessable_content ] }
)
