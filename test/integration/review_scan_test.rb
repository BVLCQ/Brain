require "test_helper"

# The sidebar's Revisão badge counts the review queue on every page, and the queue's duplicate pairs compare the open
# tasks pair by pair. A page that reads the queue too reads the shell's, so the scan runs once a page (P2-15, #258);
# Início's own test is in home_page_test.rb.
class ReviewScanTest < ActionDispatch::IntegrationTest
  # What the scan reads of the open tasks (Task.compared), each time it is asked.
  COMPARED = %(SELECT "tasks"."id", "tasks"."code", "tasks"."title", "tasks"."link")

  PAGES = {
    "Revisão" => -> { "/revisao" },
    "Revisão, filtered by kind" => -> { "/revisao?tipo=duplicadas" },
    "a question's page" => -> { "/revisao/ASK-0901" },
    "Configurações › Extensões" => -> { "/configuracoes/extensoes" }
  }.freeze

  PAGES.each do |name, path|
    test "scans the open tasks for duplicates once on #{name}" do
      sign_in_as_owner
      scans = 0
      counter = ->(*, payload) { scans += 1 if payload[:sql].start_with?(COMPARED) }

      ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { get path.call }

      assert_response :success
      assert_equal 1, scans
    end
  end

  private
    def sign_in_as_owner
      get dev_session_path
    end
end
