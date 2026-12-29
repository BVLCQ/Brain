# frozen_string_literal: true

module Brain
  module Constants
    # The release, shown at the foot of the sidebar (spec/04 §3), where it opens Novidades.
    VERSION = "3.0.0"
    INSTALLED_PORT = 8790
    # Where the phone comes in (ADR-0035), or the next free one of ten (Brain::PhonePort): outside 8790 to 8799, which script/install gives
    # the Brains of one computer, and 8870 to 8989, the memory's.
    PHONE_PORT = 8840
    MCP_SERVER_NAME = "brain3"
    SWITCHED_MCP_SERVER_NAME = "brain"
  end
end
