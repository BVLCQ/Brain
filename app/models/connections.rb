# What Brain knows of a connection (P6-01a, spec/06 §4, ADR-0007): the probe of the agent's own connector, its
# answer stored as data (Connections::Probe), and the probe's live job (Connections::Kinds). The connection probed
# first is Google's, and only through the agent: Brain holds no Google client, token or key.
module Connections
  def self.table_name_prefix
    "connections_"
  end
end
