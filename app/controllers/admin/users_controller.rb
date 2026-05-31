module Admin
  class UsersController < BaseController
    before_action :require_administrator
    before_action :set_user, only: %i[show edit update destroy]

    def index
      @users = User.order(:login_id)
    end

    def show
      @activity_logs = @user.activity_logs.order(created_at: :desc).limit(20)
      @point_transactions = @user.point_transactions.order(created_at: :desc).limit(20)
    end

    def new
      @user = User.new(role: :model)
    end

    def create
      @user = User.new(user_params)
      assign_user_role(@user)

      if @user.save
        ActivityLogger.call(actor: current_user, subject: @user, action: "user.created", metadata: { user_id: @user.id })
        redirect_to admin_user_path(@user), notice: t("admin.users.created")
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
    end

    def update
      previous_role = @user.role
      attrs = user_params
      attrs = attrs.except(:password) if attrs[:password].blank?
      assign_user_role(@user)

      if @user.update(attrs)
        action = previous_role == @user.role ? "user.updated" : "user.role_changed"
        ActivityLogger.call(
          actor: current_user,
          subject: @user,
          action: action,
          metadata: { user_id: @user.id, from_role: previous_role, to_role: @user.role }
        )
        redirect_to admin_user_path(@user), notice: t("admin.users.updated")
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      @user.update!(disabled_at: Time.current)
      ActivityLogger.call(actor: current_user, subject: @user, action: "user.disabled", metadata: { user_id: @user.id })
      redirect_to admin_users_path, notice: t("admin.users.disabled")
    end

    private

    def set_user
      @user = User.find(params[:id])
    end

    def user_params
      params.require(:user).permit(:login_id, :display_name, :password)
    end

    def assign_user_role(user)
      role = params.dig(:user, :role)
      user.role = role if User.roles.key?(role)
    end
  end
end
