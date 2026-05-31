module Admin
  class AnswerCategoriesController < BaseController
    before_action :require_administrator
    before_action :set_answer_category, only: %i[show edit update destroy]

    def index
      @answer_categories = AnswerCategory.includes(:answer_category_names).order(:position)
    end

    def show
      redirect_to edit_admin_answer_category_path(@answer_category)
    end

    def new
      @answer_category = AnswerCategory.new(active: true)
      build_missing_names
    end

    def create
      @answer_category = AnswerCategory.new(answer_category_params)

      if @answer_category.save
        redirect_to admin_answer_categories_path, notice: t("admin.answer_categories.created")
      else
        build_missing_names
        render :new, status: :unprocessable_entity
      end
    end

    def edit
      build_missing_names
    end

    def update
      if @answer_category.update(answer_category_params)
        redirect_to admin_answer_categories_path, notice: t("admin.answer_categories.updated")
      else
        build_missing_names
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      @answer_category.update!(active: false)
      redirect_to admin_answer_categories_path, notice: t("admin.answer_categories.disabled")
    end

    private

    def set_answer_category
      @answer_category = AnswerCategory.find(params[:id])
    end

    def build_missing_names
      %w[ja en ko zh].each do |locale|
        next if @answer_category.answer_category_names.any? { |name| name.lang == locale }

        @answer_category.answer_category_names.build(lang: locale)
      end
    end

    def answer_category_params
      params.require(:answer_category).permit(
        :key,
        :icon,
        :position,
        :active,
        answer_category_names_attributes: %i[id lang name]
      )
    end
  end
end
