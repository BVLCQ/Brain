require "test_helper"

# Routes take a record's code in any form (C-04, spec/02 §1); the dot of a deliverable stays in the code.
class CodeRoutesTest < ActionDispatch::IntegrationTest
  class RecordsController < ActionController::Base
    def show
      render plain: "#{params[:id]} #{request.format.symbol}"
    end
  end

  test "routes the current and the legacy forms of a code" do
    {
      "/tarefas/TASK-0146" => "TASK-0146 html", "/tarefas/A-0146" => "A-0146 html", "/tarefas/a-146" => "a-146 html",
      "/tarefas/TASK-0146.json" => "TASK-0146 json", "/projetos/PROJ-3" => "PROJ-3 html",
      "/projetos/PROJ-3.2" => "PROJ-3.2 html", "/projetos/P3.2" => "P3.2 html", "/projetos/PROJ-3.2.json" => "PROJ-3.2 json"
    }.each do |path, body|
      with_code_routes do
        get path

        assert_response :success, path
        assert_equal body, response.body, path
      end
    end
  end

  test "routes nothing that is not a code of the resource" do
    [ "/tarefas/GOAL-1", "/tarefas/marina-demo", "/tarefas/TASK-", "/tarefas/D-0001", "/projetos/TASK-0146" ].each do |path|
      with_code_routes do
        get path

        assert_response :not_found, path
      end
    end
  end

  private
    def with_code_routes(&)
      with_routing do |routes|
        routes.draw do
          scope module: "code_routes_test" do
            resources :tasks, path: "tarefas", only: :show, controller: "records", constraints: { id: Codes.pattern("TASK") }
            resources :projects, path: "projetos", only: :show, controller: "records", constraints: { id: Codes.pattern("PROJ") }
          end
        end

        yield
      end
    end
end
