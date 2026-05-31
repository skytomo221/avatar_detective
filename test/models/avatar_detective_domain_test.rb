require "test_helper"

class AvatarDetectiveDomainTest < ActiveSupport::TestCase
  setup do
    create_answer_categories
    @model = create_user(login_id: "model")
    @admin = create_user(login_id: "admin", role: :administrator)
  end

  test "user role and disabled helpers" do
    assert @model.model?
    assert @admin.administrator?
    assert @model.active?

    @model.update!(disabled_at: Time.current)

    assert @model.disabled?
  end

  test "submission generates uuid, to_param and default answer slots" do
    submission = Submission.create!

    assert_match(/\A[0-9a-f-]{36}\z/, submission.uuid)
    assert_equal submission.uuid, submission.to_param
    assert_equal 5, submission.answer_slots.count
  end

  test "submission computed status and completed state follow answer slots" do
    submission = Submission.create!

    assert_equal :queued, submission.computed_status
    assert_not submission.completed?

    submission.answer_slots.each { |slot| slot.mark_skipped!(actor: @model) }
    submission.reload

    assert_equal :skipped, submission.computed_status
    assert submission.completed?
    assert_not_nil submission.completed_at
  end

  test "answer creator marks answer slot answered and awards model points" do
    submission = Submission.create!
    slot = submission.answer_slots.first

    answer = AnswerCreator.call(
      answer_slot: slot,
      actor: @model,
      attributes: { name: "Example Avatar" }
    )

    assert_predicate answer, :persisted?
    assert_predicate slot.reload, :answered?
    assert_equal 10, @model.reload.points
  end

  test "administrator answer creation does not award points" do
    submission = Submission.create!
    slot = submission.answer_slots.first

    AnswerCreator.call(
      answer_slot: slot,
      actor: @admin,
      attributes: { name: "Admin Answer" }
    )

    assert_equal 0, @admin.reload.points
  end

  test "agreement is unique per user subject and kind" do
    other_model = create_user(login_id: "other-model")
    submission = Submission.create!
    slot = submission.answer_slots.first
    answer = AnswerCreator.call(
      answer_slot: slot,
      actor: other_model,
      attributes: { name: "Example Avatar" }
    )

    AgreementCreator.call(user: @model, subject: answer)

    assert_raises(AgreementCreator::AgreementError) do
      AgreementCreator.call(user: @model, subject: answer)
    end
  end
end
