# Every component of the design system in one catalogue, for the people who build Brain (P2-01, ui-style.md). Its
# route exists only in development and test; test/static/dev_routes_test.rb proves production has none.
class StyleguidesController < ApplicationController
  SECTIONS = %w[ cores tipografia botoes chips campos tabela lista abas dialogo alertas cartoes numeros progresso teclas
    icones avisos vazio job ].freeze

  layout "styleguide"
  skip_before_action :set_shell

  def show
    @sections = SECTIONS
  end
end
