module Processes
  # The `processes.reinstate` command's class (P3-11a): retirement's inverse, the owner's act, which brings a retired
  # process back to active.
  class Reinstate
    def self.call(params)
      process = Process.find_by_code!(params["code"])
      process.reinstate

      { "code" => process.code, "status" => process.status }
    end
  end
end
