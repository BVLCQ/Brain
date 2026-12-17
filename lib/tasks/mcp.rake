namespace :mcp do
  desc "Write the snapshots of the MCP contract (spec/03 §7): the server, its tools per token, prompts and resources, and brain://contract"
  task snapshot: :environment do
    Rails.root.join(BrainMcp::Endpoint::SNAPSHOT).tap do |path|
      path.dirname.mkpath
      path.write("#{JSON.pretty_generate(BrainMcp::Endpoint.snapshot)}\n")
    end
    Rails.root.join(BrainMcp::Contract::SNAPSHOT).write(BrainMcp::Contract.markdown)
  end
end
