# What turning an extension on does, shown before it happens (spec/11 §5.6; the owner's pick A of `ext-cadeia`): its
# chain in the order it turns on, with what is already on; the permissions of what turns on, summed (R3); and each
# door of the chain, asked the first time and restored after (O-07). A chain of one with no door to ask turns on at
# once, from its switch.
class Extension::Activation
  Step = Data.define(:name, :title, :on)

  attr_reader :name

  def initialize(name)
    @name = name.to_s
    @on = Extension.on.pluck(:name)
  end

  def manifest
    registry.manifest(name)
  end

  def title
    manifest&.title || name
  end

  def on?
    @on.include?(name)
  end

  # Every extension of the chain, dependencies first and this one last, each with whether it is on already.
  def steps
    @steps ||= chain.map { Step.new(name: it, title: registry.manifest(it).title || it, on: @on.include?(it)) }
  end

  # Why it cannot turn on, in the owner's words: not in this version, or a chain the resolver refuses (spec/11 §5).
  def refusal
    chain
    @refusal
  end

  def turning_on
    steps.reject(&:on).map(&:name)
  end

  def permissions
    Extension::Permissions.new(turning_on.map { registry.manifest(it) }).lines
  end

  # The doors of what turns on: those never consented, which the owner is asked about now, and those he consented to
  # before, which come back as they were.
  def doors
    @doors ||= DoorSetting.of(DoorSetting.declared.select { |_door, extension| turning_on.include?(extension) }.keys)
  end

  def asked_doors
    doors.reject(&:enabled)
  end

  def restored_doors
    doors.select(&:enabled)
  end

  def immediate?
    refusal.nil? && turning_on.one? && asked_doors.none?
  end

  private
    # What it needs that is on already, and what turns on now, in the order they turn on.
    def chain
      @chain ||= if manifest
        resolver = Brain::Extensions::Resolver.new(registry.manifests)
        turning_on = resolver.chain(name, on: @on)
        resolver.order(already_on(resolver) | turning_on)
      else
        @refusal = Brain::Extensions::Refused.new(:not_loaded, field: "name", extension: name).message
        []
      end
    rescue Brain::Extensions::Refused => refusal
      @refusal = refusal.message
      []
    end

    # What the chain needs that is on now: with several providers of a capability, the chain alone cannot say which.
    def already_on(resolver)
      resolver.chain(name, on: []) & @on
    rescue Brain::Extensions::Refused
      @on.include?(name) ? [ name ] : []
    end

    def registry
      Brain::Extensions.registry
    end
end
