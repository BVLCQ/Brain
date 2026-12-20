# A write whose only face is JSON (`ui: false`): any other format, `Accept: */*` and a page's form included, is refused
# (406) before the action writes. GET commands with `ui: false` are refused in Commandable, before the action reads
# (#313). Commandable has judged the params by then, and nothing else.
module JsonOnly
  extend ActiveSupport::Concern

  included do
    before_action { raise ActionController::UnknownFormat unless request.format.json? }
  end
end
