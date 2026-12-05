# frozen_string_literal: true

# name: discourse_automation_topic_with_date
# about: Adds a "Topic with Date" scriptable to discourse-automation. Creates a topic with a computed {{date}} placeholder and optional wiki support.
# version: 0.1
# authors: ACoLab
# url: https://github.com/acolab/discourse_automation_topic_with_date
# required_version: 2.7.0

after_initialize do
  require_relative "lib/discourse_automation_topic_with_date/event_date"
  require_relative "lib/discourse_automation_topic_with_date/recurring_event"

  DiscourseAutomation::Scriptable.add("topic_with_date") do
    version 1

    field :title, component: :text, required: true, accepts_placeholders: true
    field :body, component: :post, required: true, accepts_placeholders: true
    field :category, component: :category, required: true
    field :tags, component: :tags
    field :wiki, component: :boolean
    field :days_in_advance,
          component: :text,
          validator: ->(days_in_advance) do
            if !DiscourseAutomationTopicWithDate::EventDate.valid_days_in_advance?(days_in_advance)
              I18n.t("discourse_automation.scriptables.topic_with_date.invalid_days_in_advance")
            end
          end
    field :date_format, component: :text

    placeholder :date

    triggerables %i[recurring_event]

    script do |context, fields, automation|
      date_format = fields.dig("date_format", "value").presence || "%d/%m/%Y"

      # "timezone" is a field of the recurring_event trigger. "execute_at"
      # is absent when the automation is triggered manually.
      computed_date =
        DiscourseAutomationTopicWithDate::EventDate.compute(
          posting_time: context["execute_at"] || Time.zone.now,
          timezone: fields.dig("timezone", "value"),
          days_in_advance: fields.dig("days_in_advance", "value").to_i,
        ).strftime(date_format)

      placeholders = (context["placeholders"] || {}).merge({ date: computed_date })

      topic_raw = utils.apply_placeholders(fields.dig("body", "value"), placeholders)
      title = utils.apply_placeholders(fields.dig("title", "value"), placeholders)

      category_id = fields.dig("category", "value")
      category = Category.find_by(id: category_id)
      if !category
        DiscourseAutomation::Logger.warn("category of id: `#{category_id}` was not found")
        next
      end

      tags = fields.dig("tags", "value") || []

      post_creator = PostCreator.new(
        Discourse.system_user,
        raw: topic_raw,
        title: title,
        category: category.id,
        tags: tags,
      )
      new_post = post_creator.create

      if new_post.blank? || post_creator.errors.present?
        DiscourseAutomation::Logger.error(
          "Failed to create topic '#{title}': #{post_creator.errors.full_messages.join(", ")}",
        )
        next
      end

      if fields.dig("wiki", "value")
        new_post.revise(Discourse.system_user, wiki: true)
      end
    end
  end

  DiscourseAutomation::Triggerable.add(:recurring_event) do
    field :start_date, component: :date_time, required: true
    field :repeats,
          component: :choices,
          required: true,
          extra: {
            content:
              DiscourseAutomationTopicWithDate::RecurringEvent::REPEATS.map do |id|
                { id: id, name: "discourse_automation.triggerables.recurring_event.repeats.#{id}" }
              end,
          }
    field :weeks_interval,
          component: :text,
          validator: ->(weeks_interval) do
            if !DiscourseAutomationTopicWithDate::RecurringEvent.valid_weeks_interval?(weeks_interval)
              I18n.t("discourse_automation.triggerables.recurring_event.invalid_weeks_interval")
            end
          end
    field :timezone,
          component: :text,
          required: true,
          validator: ->(timezone) do
            if !DiscourseAutomationTopicWithDate::RecurringEvent.valid_timezone?(timezone)
              I18n.t(
                "discourse_automation.triggerables.recurring_event.invalid_timezone",
                timezone: timezone,
              )
            end
          end

    # Runs on the automation when it is saved, after its fields are. Does
    # nothing while the trigger's fields are still empty (eg. right after a
    # trigger change, which deletes all fields).
    validate do
      trigger_fields =
        DiscourseAutomation::Field.where(automation_id: id, target: "trigger").pluck(:name, :metadata).to_h
      start_date = trigger_fields.dig("start_date", "value")
      repeats = trigger_fields.dig("repeats", "value")
      timezone = trigger_fields.dig("timezone", "value")

      if start_date.present? && repeats.present? &&
           DiscourseAutomationTopicWithDate::RecurringEvent.valid_timezone?(timezone)
        start_date_error =
          DiscourseAutomationTopicWithDate::RecurringEvent.start_date_error(
            start_date: Time.parse(start_date),
            repeats: repeats,
            timezone: timezone,
          )
        if start_date_error
          errors.add(
            :base,
            I18n.t("discourse_automation.triggerables.recurring_event.#{start_date_error}"),
          )
        end
      end
    end

    on_update do |automation, fields, previous_fields|
      DiscourseAutomationTopicWithDate::RecurringEvent.setup_pending_automation(
        automation,
        fields,
        previous_fields,
      )
    end
    on_call do |automation, fields, previous_fields|
      DiscourseAutomationTopicWithDate::RecurringEvent.setup_pending_automation(
        automation,
        fields,
        previous_fields,
      )
    end

    enable_manual_trigger
  end
end
