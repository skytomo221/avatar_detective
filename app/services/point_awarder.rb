class PointAwarder
  def self.call(...)
    new(...).call
  end

  def initialize(user:, reason:, activity_log: nil, metadata: {}, points: nil)
    @user = user
    @reason = reason.to_s
    @activity_log = activity_log
    @metadata = metadata || {}
    @points = points
  end

  def call
    return nil unless @user&.model? || @reason == "manual_adjustment"

    amount = @points || PointTransaction::REASON_POINTS.fetch(@reason)
    return nil if duplicate?

    ApplicationRecord.transaction do
      @user.lock!

      next_points = @user.points + amount
      if next_points.negative?
        @user.errors.add(:points, :greater_than_or_equal_to, count: 0)
        raise ActiveRecord::RecordInvalid.new(@user)
      end

      transaction = PointTransaction.create!(
        user: @user,
        activity_log: @activity_log,
        points: amount,
        reason: @reason,
        metadata: @metadata
      )

      @user.update!(points: next_points)
      transaction
    end
  end

  private

  def duplicate?
    return false if %w[manual_adjustment reversal].include?(@reason)

    duplicate_key = %w[
      answer_id
      answer_slot_id
      agreement_id
      metadata_candidate_id
    ].find { |key| @metadata.key?(key.to_sym) || @metadata.key?(key) }

    return false unless duplicate_key

    duplicate_value = @metadata[duplicate_key.to_sym] || @metadata[duplicate_key]

    @user.point_transactions.where(reason: @reason).any? do |transaction|
      transaction.metadata[duplicate_key] == duplicate_value ||
        transaction.metadata[duplicate_key.to_sym] == duplicate_value
    end
  end
end
