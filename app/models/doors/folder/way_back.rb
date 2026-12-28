# What is offered of the folders rounds made, in Atividade and in "O que o agente fez sozinho" (`elsewhere:`, Eventable.acts). A folder's undo is an
# act of its own, with his yes to exactly that (OpportunityDrive's `remove`), on the folder's page: the line says Desfazer and leads there, while
# there is one to press. Worked out for all of them at once, however many there are.
class Doors::Folder::WayBack
  class << self
    # { event id => state }, as Event.undone_elsewhere has them.
    def of(events)
      events.group_by(&:eventable_id).reduce({}) do |states, (setting, made)|
        states.merge(new(DoorSetting.find_by(id: setting), made).states)
      end
    end
  end

  def initialize(setting, events)
    @setting, @events = setting, events
  end

  def states
    @events.to_h do |event|
      code = event.particulars["code"]
      state = known[code]&.left_of(event.source) || :told
      [ event.id, state == :elsewhere && !code.in?(pressable) ? :told : state ]
    end
  end

  private
    def known = @known ||= @setting&.root ? Doors::Folder::Standing.all(@setting.door, @setting.root) : {}

    # Those whose page is there: the extension is on, and has the record.
    def pressable = @pressable ||= DoorSetting.page(@setting.door).then { it&.on? ? it.among(known.keys) : [] }
end
