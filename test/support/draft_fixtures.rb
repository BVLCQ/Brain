require "support/store_fixtures"
require "support/demo_stand_in"

# Drafts of an agent's (P7-06d), beside the packages' folder of the test, with a demo that starts no program (DemoStandIn).
module DraftFixtures
  extend ActiveSupport::Concern
  include StoreFixtures, DemoStandIn, DiskFixtures

  # The packages' folder, with nothing installed, and the drafts beside it.
  def with_drafts
    in_store { yield }
  ensure
    FileUtils.rm_rf(drafts)
  end

  def drafts = @packages.dirname.join("#{@packages.basename}-drafts")

  # A draft as his agent leaves one: what `write` makes, in the drafts' folder.
  def draft(name = "pedidos_demo", &write)
    here, @packages = @packages, drafts.tap { it.mkpath(mode: 0o700) }
    FileUtils.rm_rf(@packages.join(name))
    write ? write.call : write_records(name)
    Extension::Draft.find(name)
  ensure
    @packages = here
  end

  # A change his agent makes in one file of it.
  def edit_draft(name = "pedidos_demo", file: "extension.yml")
    drafts.join(name, file).then { it.write(yield(it.read)) }
  end

  # An entry he has, installed from the draft by the two presses.
  def install_draft(name = "pedidos_demo")
    in_person { Extension::Offer.take(Extension::Draft.find(name).path.to_s).then { it.installation(shown: it.shown).call } }
  end
end
