require "test_helper"

# What a page says of itself to somebody who does not see it (WCAG 2.2, docs/reports/accessibility.md): its title, what a button alone is
# about, and what a field asks for.
class AccessibleNamesTest < ActionDispatch::IntegrationTest
  include TaskTestHelper

  setup { get dev_session_path }

  test "titles a page by the form open over it first, and by its own name alone without one (2.4.2)" do
    { tasks_path => "Tarefas", new_task_path => "Nova tarefa · Tarefas", edit_task_path("TASK-0901") => /\AEditar .+ · / }.each do |path, title|
      get path
      assert_select "head title", { count: 1, text: title }, path
    end
  end

  # A name is escaped once: the browser shows what he typed.
  test "titles a page by a name with & and quotes as he wrote it, in the demo too" do
    name = %(Pão & café d'água "da casa" <br>)
    task = acting_as(:owner) { Task.open(title: name) }

    { task_path(task) => "", edit_task_path(task) => /\AEditar .+ · / }.each do |path, before|
      get path
      assert_match(/#{before}.*#{Regexp.escape(name)}\z/, css_select("head title").sole.text, path)
    end

    Rails.configuration.x.demo = true
    get task_path(task)
    assert_match(/\ADemonstração · .*#{Regexp.escape(name)}\z/, css_select("head title").sole.text)
  ensure
    Rails.configuration.x.demo = false
  end

  test "names the card that a card's button acts on (2.4.4)" do
    acting_as(:owner) { extensions(:opportunities).turn_on }

    { tasks_path => "[data-command=card-move]",
      "/portfolio?aba=oportunidades" => "[data-command=opportunity-card-move], [data-command=opportunity-card-edit]" }.each do |path, buttons|
      get path
      found = css_select(buttons)
      assert_not_empty found, path
      found.each { assert_select "[id='#{it["aria-describedby"]}']", { count: 1, text: /\S/ }, "#{path}: #{it}" }
    end
  end

  test "tells the browser which of his own details a field asks for (1.3.5)" do
    get edit_settings_profile_path

    asked = css_select("dialog [data-form-field][autocomplete]").to_h { [ it["data-form-field"], it["autocomplete"] ] }
    assert_equal({ "name" => "name", "role" => "organization-title", "email" => "email" }, asked.slice("name", "role", "email"))
  end
end
