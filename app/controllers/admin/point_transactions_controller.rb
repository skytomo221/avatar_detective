module Admin
  class PointTransactionsController < BaseController
    def index
      @point_transactions = visible_point_transactions.order(created_at: :desc).limit(200)
      @users = User.order(:login_id) if current_user.administrator?
    end

    def show
      @point_transaction = visible_point_transactions.find(params[:id])
    end

    def create
      require_administrator

      user = User.find(params[:user_id])
      activity_log = ActivityLogger.call(
        actor: current_user,
        subject: user,
        action: "point_transaction.created",
        metadata: {
          user_id: user.id,
          adjusted_by_id: current_user.id,
          comment: params[:note]
        }
      )

      PointAwarder.call(
        user: user,
        reason: "manual_adjustment",
        activity_log: activity_log,
        points: params[:points].to_i,
        metadata: {
          adjusted_by_id: current_user.id,
          comment: params[:note]
        }
      )

      redirect_to admin_point_transactions_path, notice: t("admin.point_transactions.created")
    rescue ActiveRecord::RecordInvalid => error
      redirect_to admin_point_transactions_path, alert: error.record.errors.full_messages.to_sentence
    end

    private

    def visible_point_transactions
      return PointTransaction.all if current_user.administrator?

      current_user.point_transactions
    end
  end
end
