# A command whose only face is JSON: one the agents call and the owner's pages have no control for (`ui: false`). Any
# other format, `Accept: */*` and a page's form included, is refused (406) before the action reads or writes anything;
# Commandable has judged the params by then, and nothing else.
module JsonOnly
  extend ActiveSupport::Concern

  included do
    before_action { raise ActionController::UnknownFormat unless request.format.json? }
  end
end
