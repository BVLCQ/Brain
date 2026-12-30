# "O Brain na tela de início" (P8-18; the owner's pick A of `celular`): the steps of the phone he is on, and the other's a press away. The
# window comes after the phone is in, so that it copies the phone's cookie (ADR-0035 item 8). On the computer there is no such page.
class PhoneIconsController < ApplicationController
  PHONES = %w[ iphone android ].freeze

  phone_pages :show

  before_action { head :not_found unless Current.from_a_phone? }

  def show
    @phone = PHONES.find { it == params[:aparelho] } || PHONES.find { it == Current.device.kind } || PHONES.first
  end
end
