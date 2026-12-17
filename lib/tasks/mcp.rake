namespace :mcp do
  desc "Write the snapshot of the MCP contract (spec/03 §7): the server's instructions and the tool list per token"
  task snapshot: :environment do
    Rails.root.join(BrainMcp::Endpoint::SNAPSHOT).tap do |path|
      path.dirname.mkpath
      path.write("#{JSON.pretty_generate(BrainMcp::Endpoint.snapshot)}\n")
    end
  end
end
