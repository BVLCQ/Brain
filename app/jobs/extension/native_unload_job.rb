# The code of a native extension that an agent or an unattended run turned off leaves memory as Brain starts again, which waits for
# what is at work to end (Extension::Natives.leave_memory). Its pages and commands went at once. After the start nothing is left
# to do, whoever asked for it.
class Extension::NativeUnloadJob < ApplicationJob
  queue_as :default

  WAIT = 30.seconds

  def self.look_later = set(wait: WAIT).perform_later

  def perform
    self.class.look_later if Extension::Natives.leave_memory == :waiting
  end
end
