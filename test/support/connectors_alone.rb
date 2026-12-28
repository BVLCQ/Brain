# What a run with nobody present is once P4-13i's commit gives it his connectors (Doors::AgentRun::CONNECTORS_ALONE), for the block alone.
module ConnectorsAlone
  def with_connectors_alone
    set_connectors_alone true
    yield
  ensure
    set_connectors_alone false
  end

  private
    def set_connectors_alone(value)
      Doors::AgentRun.send(:remove_const, :CONNECTORS_ALONE)
      Doors::AgentRun.const_set(:CONNECTORS_ALONE, value)
    end
end
