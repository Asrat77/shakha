class DashboardController < ApplicationController
  before_action :authenticate!

  def show
    @sessions = Shakha::Session.for(current_user)
  end
end
