namespace :brain do
  namespace :install do
    # Runs before the app can boot, with no environment: the app's own secret_key_base lives in these credentials.
    desc "Make the instance's master.key and credentials in BRAIN_DATA_DIR, keeping any that work (ADR-0004; script/install)"
    task :credentials do
      require_relative "../brain/instance_credentials"

      data_dir = ENV["BRAIN_DATA_DIR"].to_s
      abort "BRAIN_DATA_DIR is not set: the credentials belong in the data directory." if data_dir.empty?

      puts Brain::InstanceCredentials.new(data_dir).ensure!
    end
  end
end
