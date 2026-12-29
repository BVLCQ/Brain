# What turning an extension off does, shown before it happens (spec/11 §5.6; the owner's pick B of `ext-desligar`,
# before and after): the extensions that turn off with it, dependents first; those that stay on with less, because they
# only enhance one that goes; its pending Revisão items, counted, which leave the queue and come back when it is turned
# on (O-06); and the doors whose consent is kept for then (O-07). Nothing is deleted (R14). With no dependent and no
# item waiting it turns off at once, from its switch.
class Extension::Deactivation
  Lesser = Data.define(:name, :title, :without)

  attr_reader :name

  # `queue` is the Revisão queue when the caller has it already.
  def initialize(name, queue: nil)
    @name = name.to_s
    @on = Extension.on.pluck(:name)
    @queue = queue
  end

  def title
    registry.manifest(name)&.title || name
  end

  # Off for whoever speaks now. A native's code is out only by its own switch, which takes it out of the boot file too.
  def turn_off(**provenance)
    row = Extension.find_by!(name:)
    raise Brain::Extensions::Refused.new(:native_switch, field: "name", extension: name) if row.native?

    row.turn_off(**provenance)
  end

  def on?
    @on.include?(name)
  end

  # The extensions that turn off, dependents first and this one last.
  def turning_off
    @turning_off ||= on? ? Extension.resolver.shutdown(name, on: @on) : []
  end

  def dependents
    turning_off - [ name ]
  end

  # The extensions that stay on, without the part an extension that goes gave them.
  def with_less
    (@on - turning_off).sort.filter_map do |other|
      if (manifest = registry.manifest(other)) && (lost = manifest.enhances.keys & turning_off).any?
        Lesser.new(name: other, title: manifest.title || other, without: lost.map { title_of(it) })
      end
    end
  end

  # The Revisão items that wait for the owner and leave the queue with these extensions.
  def waiting
    @waiting ||= (@queue || ReviewQueue.new).items_of(turning_off)
  end

  # The doors the owner consented to, closed while their extension is off and open again when it comes back.
  def kept_doors
    DoorSetting.of(DoorSetting.declared.select { |_door, extension| turning_off.include?(extension) }.keys).select(&:enabled)
  end

  def title_of(other)
    registry.manifest(other)&.title || other
  end

  def immediate?
    on? && dependents.none? && waiting.none?
  end

  private
    def registry
      Brain::Extensions.registry
    end
end
