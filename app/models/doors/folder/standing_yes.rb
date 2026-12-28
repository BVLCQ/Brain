# The one yes of the owner's that stays (J-05, ADR-0003's door row, ADR-0033 item 11): under it a round of Auto-sync makes, with nobody
# asked, the folders that are missing (Doors::Folder::Round). It is an approval of the door, given in person on its own sheet, and what it
# binds is its terms and no folder: the root, the agent, how many a round makes and the door's declaration.
#
# It ends for good with whatever changes one of those, though that changes back, and a new one is his to give: what ended it is read from the
# events since (`ended_by`), so nothing has to remember to end it. What changes with no event of its own, the declaration or which agent the
# doors have, is written down by whoever sees it first, a round or the schedule's look (`record_ends`). He takes it back as he does any
# approval (Approval#withdraw).
class Doors::Folder::StandingYes
  KIND = "drive_folders_standing"
  # The action of the door's manifest that a ruling lets go this way (Brain::Extensions::Manifest::STANDING_APPROVALS).
  ACTION = "sync"
  PER_ROUND = 5

  # What ends it, by whose event it is, with the word the page has for each.
  OF_THE_DOOR = { "door_setting_disabled" => "door", "door_setting_enabled" => "door", "door_setting_root_changed" => "root", "door_setting_folders_ended" => "terms" }.freeze
  OF_THE_EXTENSION = { "extension_disabled" => "extension", "extension_enabled" => "extension", "extension_removed" => "extension" }.freeze
  OF_THE_AGENT = { "harness_connected" => "agent", "harness_disconnected" => "agent", "harness_config_folder_changed" => "agent" }.freeze
  OF_BRAIN = { "restore_applied" => "restored" }.freeze
  ENDS = { **OF_THE_DOOR, **OF_THE_EXTENSION, **OF_THE_AGENT, **OF_BRAIN }.freeze

  class << self
    # What he is asked to approve now, or nil with no root or no agent.
    def payload(setting)
      root, agent = setting.root, Doors::AgentRun.agent
      { "kind" => KIND, "act" => Doors::Folder::MAKE, "agent" => agent.slug, "root" => root, "per_round" => PER_ROUND, "declaration" => setting.fingerprint } if root && agent
    end

    def command_of(setting) = "#{setting.extension}.#{ACTION}"
    def of(setting) = new(setting, Approval.standing.where(approvable: setting).order(:id).last)

    # Writes down each one whose terms changed, so that their coming back revives nothing.
    def record_ends
      DoorSetting.where(id: Approval.standing.where(withdrawn_at: nil).select(:approvable_id)).each { |setting| setting.record_folders_ended if of(setting).drifted? }
    end

    # The approval a round's send goes out under, asked before each time its agent starts: that very one (`only`), in force, and for a payload
    # that is a round's and within its terms. Once a send wrote under it, the look that says what became of that goes though it ended
    # meanwhile: it only reads, and without it nobody would know of a folder that is there.
    def verify(setting, payload, only:, look: false)
      return only if look && Approval.standing.exists?(id: only) && Doors::Folder::Sending.began?(only, payload)

      yes = ApplicationRecord.uncached { of(setting).then { it if it.in_force? && it.approval == only } }
      within = payload["round"] && payload.values_at("act", "root", "agent") == self.payload(setting)&.values_at("act", "root", "agent")
      yes && within ? yes.approval : raise(Brain::Error::GateRequired, Doors::Folder::Round.words(:ended))
    end
  end

  attr_reader :approval

  # `approval` is the last one he gave, in force or not, or nil.
  def initialize(setting, approval)
    @setting, @approval = setting, approval
  end

  def given? = approval.present?
  def in_force? = given? && ended.nil?

  # Why it is no more, in a word: `withdrawn`, one of ENDS, or `terms` when what he would approve now is not what he did.
  def ended
    return if approval.nil?
    return "withdrawn" if approval.withdrawn?

    ENDS[ended_by&.action&.to_s] || ("terms" if drifted?)
  end

  # Whether its terms are not what they were, and no event says so yet.
  def drifted? = given? && !approval.withdrawn? && ended_by.nil? && !approval.binds?(self.class.payload(@setting))

  private
    def ended_by
      since = Event.where(id: approval.events.minimum(:id).to_i.succ..)
      [ since.where(action: OF_THE_DOOR.keys, eventable: @setting), since.where(action: OF_THE_EXTENSION.keys, eventable: Extension.find_by(name: @setting.extension)),
        since.where(action: OF_THE_AGENT.keys, eventable_type: "Harness", eventable_id: ..agent_id), since.where(action: OF_BRAIN.keys) ].filter_map { it.order(:id).first }.min_by(&:id)
    end

    # The one it names, or any that goes before it when the doors' agent is chosen (Doors::AgentRun.agent), may be another account's since.
    def agent_id = Harness.find_by(slug: Doors::AgentRun.agent&.slug)&.id
end
