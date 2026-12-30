# frozen_string_literal: true

require_relative "server_name"

module Brain
  # What the app is called on this computer now (B-10, P9-03c): "Brain 3", and "Brain" from the moment the switch from Brain 2 gave it the name until the
  # way back begins. It is what a person reads: the icon, the installed window's manifest, the messages of the command. The journal of the switch says it, as it
  # says the agents' name (Brain::ServerName), so an install, an update and an older database restored all read the same: script/install asks it through
  # `brain3 icon`.
  #
  # What is no name stays as it was, whatever this says: the login service, the bundle ids, the marks, the `brain3` command (ADR-0036 item 17).
  module AppName
    NAMES = [ FIRST = "Brain 3", SWITCHED = "Brain" ].freeze

    module_function

    def at(data_dir) = ServerName.switched?(data_dir, "names_at") ? SWITCHED : FIRST
  end
end
