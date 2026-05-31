module Admin
  class ActivityLogsController < BaseController
    def index
      @activity_logs = visible_logs.order(created_at: :desc).limit(200)
    end

    def show
      @activity_log = visible_logs.find(params[:id])
    end

    private

    def visible_logs
      return ActivityLog.all if current_user.administrator?

      ActivityLog.where(actor: current_user)
    end
  end
end
