# The owner at his own screen, as whoever replaces all of his data at once asks for him (Backup::Restore): an argument it
# cannot run without, so no caller can forget to ask. One is only made while he speaks for himself on Brain's page: an
# agent, relaying his words or not, an extension, an unattended run, a token's call and the undo of something else are
# refused here. It serves once.
class Backup::InPerson
  class << self
    def now
      judge
      new
    end

    # Raises unless the owner himself speaks now.
    def judge
      return if Current.voice == "owner" && Current.via == "ui" && Current.undoing.nil?

      if Current.voice.in?([ nil, "unattended", "system" ])
        raise Brain::Error::ForbiddenPresence, I18n.t("restores.refusals.unattended")
      else
        raise Brain::Error::GateRequired, I18n.t("restores.refusals.agent")
      end
    end

    private :new
  end

  # Spends it, for the one act it is given to, and answers what that act's plan keeps of him, which the program that does
  # the switch reads again (Brain::Updater::Restore::Switcher). He has to be there still.
  def spend
    raise Brain::Error::GateRequired, I18n.t("restores.refusals.used") if @spent

    self.class.judge
    @spent = true
    { "presence" => "owner", "via" => "ui", "at" => Time.current.utc.iso8601 }
  end
end
